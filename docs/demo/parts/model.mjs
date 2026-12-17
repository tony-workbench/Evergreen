// What the app holds and does behind Today, driven by the real engines: the plan, the week's suggestions, a meeting or rain
// on a workout, a sentence asked, and memory. It draws nothing; each change is followed by `changed()`.
import { MINUTE, NOW, DAY, OFFSET_MINUTES, TODAY, clock24, dayStart, iso, parse } from './clock.mjs';
import { call } from './engines.mjs';
import { Memory } from './memory.mjs';
import { WET, defendedSlot, dryWindow, freeTime, moveIntent } from './rules.mjs';
import { emptyHistory, gyms, homeRules, meetings, rainChance, runnerHistory } from './seeds.mjs';
import * as words from './words.mjs';
import { Workout } from './workout.mjs';

/** The meeting starts this long before the run it lands on, and takes an hour. */
const MEETING_EARLY = 15 * MINUTE;
const MEETING_LENGTH = 60 * MINUTE;

const isTodaysStrength = ({ activity, start }) => activity === 'strength' && dayStart(start) === TODAY;

/** The app's state and what each button does to it. */
export class Phone {
  /** @param {() => void} changed - Called after every change, to draw it. `seed` starts someone's day. */
  constructor(changed) {
    this.changed = changed;
  }

  /**
   * Starts one made-up person over.
   *
   * @param {'meeting' | 'rain' | 'ask' | 'week' | 'home'} name - Who, and what is waiting for them.
   */
  seed(name) {
    const atHome = name === 'home';
    this.now = NOW;
    this.rules = atHome ? homeRules : null;
    this.history = atHome ? emptyHistory : runnerHistory;
    this.busy = atHome ? [] : [...meetings];
    this.memory = new Memory(this.history);
    this.plan = [];
    this.kept = new Set();
    this.answered = new Set();
    Object.assign(this, { clash: null, rain: null, move: null, declined: null, notUsed: null });
    Object.assign(this, { ask: null, placement: null, pending: null, homeDone: false });
    this.workout = atHome ? new Workout(this.rules) : null;
    this.planWeek();
    if (name === 'meeting' || name === 'rain' || name === 'ask') this.addAll();
    if (name === 'rain') this.#lookForRain();
    this.changed();
  }

  // The week

  /** The week from the plan engine's own rules, as the app plans it when its AI can't be reached. */
  planWeek() {
    const week = call('recommendWeek', {
      now: iso(this.now),
      history: this.history,
      memory: { rows: this.memory.rows },
      calendar: this.busy.map(times),
      ...(this.rules && { rules: this.rules, doneToday: this.homeDone }),
    });
    this.summary = week.summary ?? '';
    /** With the person's rules: how many days at home train this week, today included once it is done. */
    this.homeDays = week.homeWeek?.days.filter((day) => day.focus).length;
    const lengths = (week.sessions ?? []).map((session) => session.minutes);
    this.sessions = (week.sessions ?? []).map((session) => ({
      ...session,
      start: parse(session.start),
      end: parse(session.start) + session.minutes * MINUTE,
      reason: withoutFalseLongest(session.reason, session.minutes, lengths),
    }));
  }

  /** The suggestions still open: not on the plan, not answered, and not today's strength once that is done. */
  get suggestions() {
    return this.sessions.filter(
      (one) => !this.answered.has(one.id) && !this.plan.some((item) => item.id === one.id) && !(this.homeDone && isTodaysStrength(one)),
    );
  }

  /** The suggestion in the hero: the one that rests on the most of what is remembered, then the soonest. */
  get top() {
    const known = new Set(this.memory.rows.map((row) => row.key));
    const strength = (one) => one.basedOn.filter((key) => known.has(key)).length;
    return [...this.suggestions].sort((a, b) => strength(b) - strength(a) || a.start - b.start)[0] ?? null;
  }

  /** "Add to plan": the calendar engine finds the exact time, and a plain answer goes straight on the plan. */
  add(session) {
    const result = this.#calendar({
      kind: 'add',
      activity: session.activity,
      minutes: session.minutes,
      sessionId: session.id,
      day: session.day,
      after: clock24(session.start),
      exact: true,
    });
    const plain = result.ok && !result.question && result.proposed.length === 1 && result.proposed[0].status === 'new';
    if (!plain) return this.#show(result);
    const [block] = result.proposed;
    this.plan.push({ ...session, start: parse(block.start), end: parse(block.end) });
    this.#sortPlan();
    this.declined = null;
    return this.changed();
  }

  addAll() {
    for (const session of this.suggestions) this.add(session);
  }

  /** The next workout on the plan; one already over is not. */
  get next() {
    return this.plan.find((item) => item.end > this.now) ?? null;
  }

  /** "Finish" on the workout page: today is done, and its session on the plan moves to when it was. */
  finishHome() {
    this.homeDone = true;
    const item = this.plan.find(isTodaysStrength);
    if (item) Object.assign(item, { start: this.now - (item.end - item.start), end: this.now });
    this.changed();
  }

  /** Undo of "Added": it is a suggestion again. */
  takeOff(id) {
    this.plan = this.plan.filter((item) => item.id !== id);
    this.changed();
  }

  /** "Not now": the usual time behind it is stopped, and the week is planned again. */
  notNow(session) {
    this.answered.add(session.id);
    const known = new Set(this.memory.rows.filter((row) => row.kind === 'usual_slot').map((row) => row.key));
    const keys = session.basedOn.filter((key) => known.has(key));
    this.declined = keys.length ? { id: session.id, keys, text: `Got it. I won’t plan around ${this.memory.title(keys[0])}.` } : null;
    for (const key of keys) this.memory.stop(key);
    this.planWeek();
    this.changed();
  }

  undoNotNow() {
    const { id, keys } = this.declined;
    this.answered.delete(id);
    for (const key of keys) this.restore(key);
  }

  /** What a suggestion rests on, for "Why"; `said` when its own sentence says it already. */
  basis(session) {
    const remembered = this.memory.rows
      .filter((row) => session.basedOn.includes(row.key))
      .map((row) => ({ key: row.key, text: words.remembered(row), detail: words.support(row), said: session.reason.includes('usual') }));
    const free = this.busy.length ? freeTime(session, this.busy) : null;
    return free ? [...remembered, { text: words.free.text(free), detail: words.free.detail(free) }] : remembered;
  }

  /** "Not true for me", in the Why sheet. */
  notTrue(key) {
    const text = `Got it. I won’t use ${this.memory.title(key)}, and planned your week again.`;
    this.stop(key);
    this.notUsed = { key, text };
    this.changed();
  }

  // A meeting on a workout

  /** A meeting lands on the next workout. */
  landMeeting() {
    const [run] = this.plan;
    const start = run.start - MEETING_EARLY;
    this.busy.push({ start, end: start + MEETING_LENGTH });
    this.#lookForClash();
    this.changed();
  }

  #lookForClash() {
    this.clash = null;
    for (const slot of this.plan.filter((item) => item.start > this.now)) {
      const meeting = this.busy.find((one) => one.start < slot.end && one.end > slot.start && !this.kept.has(clashKey(slot, one)));
      if (!meeting) continue;
      const taken = [...this.busy, ...this.plan.filter((item) => item !== slot)];
      this.clash = { slot, meeting, proposed: defendedSlot(slot, meeting, taken, this.now) };
      return;
    }
  }

  moveOffMeeting() {
    const { slot, meeting, proposed } = this.clash;
    this.kept.add(clashKey(slot, meeting));
    this.move = { id: slot.id, before: { ...slot }, after: { ...slot, ...proposed } };
    Object.assign(slot, proposed);
    this.#settle();
  }

  keepOnMeeting() {
    this.kept.add(clashKey(this.clash.slot, this.clash.meeting));
    this.#settle();
  }

  undoMove() {
    const slot = this.plan.find((item) => item.id === this.move.id);
    slot.start = this.move.before.start;
    slot.end = this.move.before.end;
    this.move = null;
    this.#settle();
  }

  /** "Pick another time": an hour earlier, one or two later, or the day after. */
  otherTimes(slot) {
    const hours = [-60, 60, 120].map((minutes) => slot.start + minutes * MINUTE);
    return [...hours, slot.start + DAY];
  }

  moveTo(slot, start) {
    const length = slot.end - slot.start;
    slot.start = start;
    slot.end = start + length;
    this.move = null;
    this.#settle();
  }

  #settle() {
    this.#sortPlan();
    this.#lookForClash();
    this.changed();
  }

  // Rain

  #lookForRain() {
    const [slot] = this.plan;
    const hours = [
      Math.floor((slot.start - dayStart(slot.start)) / (60 * MINUTE)),
      Math.floor((slot.end - 1 - dayStart(slot.start)) / (60 * MINUTE)),
    ];
    const chance = Math.max(...hours.map(rainChance));
    if (chance < WET) return;
    const taken = [...this.busy, ...this.plan.filter((item) => item !== slot)];
    this.rain = { slot, chance, window: dryWindow(slot, rainChance, taken, this.now), gyms, indoors: false };
  }

  /** "Move": the calendar engine picks the time in the dry stretch, and a plain answer goes straight on the plan. */
  moveForRain() {
    const { slot, window } = this.rain;
    const result = this.#calendar(moveIntent(slot.id, window));
    this.rain = null;
    if (result.question || result.proposed.length !== 1) return this.#show(result);
    const before = { ...slot };
    this.#write(result.proposed[0]);
    this.move = { id: slot.id, before, after: { ...slot }, picked: true };
    return this.changed();
  }

  goIndoors() {
    this.rain.indoors = true;
    this.changed();
  }

  keepInRain() {
    this.rain = null;
    this.changed();
  }

  // The calendar engine

  #calendar(asked) {
    return call('calendarPlan', { ...this.#week(), ...(typeof asked === 'string' ? { request: asked } : { intent: asked }) });
  }

  #week() {
    const slots = this.memory.rows
      .filter((row) => row.kind === 'usual_slot')
      .map(({ key, data }) => ({ key, activity: data.activity, weekday: data.weekday, hour: data.hour, minutes: data.minutes }));
    return {
      now: iso(this.now),
      tzOffsetMinutes: OFFSET_MINUTES,
      events: this.busy.map((one, index) => ({ id: `busy-${index}`, title: 'Busy', ...times(one), fixed: true })),
      workouts: this.plan.map((one) => ({
        id: one.id,
        sessionId: one.id,
        activity: one.activity,
        ...times(one),
        minutes: words.minutes(one),
      })),
      memory: { slots },
      ...(this.rules && { hours: this.rules.window }),
    };
  }

  /** What the calendar engine made of a sentence: a card to confirm, or its words. */
  #show(result) {
    if (!result.ok) this.answer('Evergreen', 'I couldn’t work that out. Try saying it another way.');
    else if (!result.proposed.length && !result.question) this.answer('Calendar', result.message);
    else {
      const proposed = result.proposed.map((block) => ({ ...block, start: parse(block.start), end: parse(block.end) }));
      Object.assign(this, { ask: null, placement: { result, proposed, question: result.question } });
      this.changed();
    }
  }

  answerPlacement(answerId) {
    this.#show(call('calendarReplan', { ...this.#week(), plan: this.placement.result, change: { type: 'answer', answerId } }));
  }

  /** The dashed block dragged to another start. */
  dragPlacement(id, start) {
    this.#show(call('calendarReplan', { ...this.#week(), plan: this.placement.result, change: { type: 'drag', id, start: iso(start) } }));
  }

  confirmPlacement() {
    for (const block of this.placement.result.proposed) this.#write(block);
    this.placement = null;
    this.changed();
  }

  #write(block) {
    const id = block.sessionId ?? block.id;
    const span = { start: parse(block.start), end: parse(block.end) };
    const item = this.plan.find((one) => one.id === id || one.id === block.id);
    if (block.status === 'cancelled') this.plan = this.plan.filter((one) => one !== item);
    else if (item) Object.assign(item, span);
    else this.plan.push({ id, activity: block.activity, reason: block.reason, basedOn: [], ...span });
    this.#sortPlan();
  }

  #sortPlan() {
    this.plan.sort((a, b) => a.start - b.start);
  }

  // Ask Evergreen

  answer(who, text) {
    this.ask = { who, text };
    this.changed();
  }

  working() {
    Object.assign(this, { ask: { working: true }, placement: null, pending: null, declined: null });
    this.changed();
  }

  /** The intent the AI answered a sentence with, or the sentence itself for the engine's own rules. */
  askCalendar(asked) {
    this.#show(this.#calendar(asked));
  }

  dismiss() {
    Object.assign(this, { ask: null, placement: null, pending: null });
    this.changed();
  }

  // Memory

  stop(key) {
    this.memory.stop(key);
    this.planWeek();
    this.changed();
  }

  restore(key) {
    this.memory.restore(key);
    if (this.declined?.keys.includes(key)) {
      this.answered.delete(this.declined.id);
      this.declined = null;
    }
    if (this.notUsed?.key === key) this.notUsed = null;
    this.planWeek();
    this.changed();
  }

  /** @param {{kind: string, keys?: string[], title?: string, day?: string}} pending - The change to ask about. */
  askToForget(pending) {
    Object.assign(this, { ask: null, placement: null, pending });
    this.changed();
  }

  confirmPending() {
    const { kind, keys, title, day } = this.pending;
    this.pending = null;
    if (kind === 'stop') {
      for (const key of keys) this.memory.stop(key);
      this.answer('Memory', `Done. I won’t plan around ${title}.`);
    } else if (kind === 'day') {
      this.memory.forgetDay(day);
      this.answer('Memory', `Done. I forgot ${title}.`);
    } else {
      this.memory.forgetEverything();
      this.answer('Memory', 'Done. I forgot everything I had worked out about you.');
    }
    this.planWeek();
    this.changed();
  }

  forgetDay(day) {
    this.memory.forgetDay(day);
    this.planWeek();
    this.changed();
  }

  forgetEverything() {
    this.memory.forgetEverything();
    this.planWeek();
    this.changed();
  }

  rememberAgain() {
    this.memory.rememberAgain();
    this.planWeek();
    this.changed();
  }
}

const times = ({ start, end }) => ({ start: iso(start), end: iso(end) });
const clashKey = (slot, meeting) => `${slot.id}|${slot.start}|${meeting.start}|${meeting.end}`;

/** "It is your longest run of the week." stays only when it is longer than every other (Model/Superlatives.swift). */
function withoutFalseLongest(reason, minutes, lengths) {
  const longest = lengths.filter((one) => one >= minutes).length === 1;
  return longest ? reason : reason.replace(/ It is your longest [^.]*\./, '');
}
