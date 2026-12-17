// checkPlan applies every hard rule of the week planner to any plan; checkWeek finds only its conflicts.
import { situation, MINUTES_PER_HOUR } from './situation.mjs';
import { InputError, atDay, US_MIN, hhmm, dayISO, weekdayOf, hourOf, clock, parseDT, isoDT } from '../pytime.mjs';
import { readSession, what, dayName } from './sessions.mjs';
import { ACTIVITIES, isStopped, isRun } from '../memory.mjs';
import {
  TODAY_LEAD_MIN,
  TODAY_END_HOUR,
  MIN_SESSION,
  TOMORROW,
  HARD_EFFORT,
  DAY_BEFORE_RACE,
  TAPER_DAYS,
  TAPER_LONG_SHARE,
  TAPER_SHARE,
  WORN_RUN_MAX_MIN,
  BREAK_IN_MIN,
  EASY_EFFORT,
} from '../workouts.mjs';
import { MIN_MINUTES, MAX_MINUTES } from './context.mjs';
import { PLURAL, TIRED_WORDS } from './words.mjs';
import { pySum, pyMedian, pyRound } from '../pynum.mjs';
import { kindOf } from '../rules.mjs';
import { isDone } from '../homeweek.mjs';

/** @import { BusyInput, Conflict, PlanCheck, PlanInput, ProposedPlan } from '../types.mjs' */

export const LOAD_SLACK = 1.1; // a proposed week may sit up to 10% over the limit before it counts
export const TAPER_RUN_MAX_MIN = 45; // the taper limit for a run when the usual minutes are not known
const BREAK_IN_RUNS = 2; // the first runs in a new pair that stay short and easy
const WEEK_ORDER = 1e9; // a violation of the whole week sorts after every session's
const listOf = (args) => args?.plan?.sessions ?? args?.plan?.actions ?? args?.sessions ?? args?.actions;

/**
 * Every hard rule as a check on any plan: { pass, violations: [{ code, text, sessionId? }], hints: [{ code, action?, sessionId?, fix }] }; hints[i] is the fix for violations[i].
 * @param {{ plan?: ProposedPlan, context: PlanInput } & ProposedPlan} args
 * @returns {PlanCheck}
 */
export function checkPlan(args) {
  const s = situation(args?.context);
  const list = listOf(args);
  if (!Array.isArray(list)) throw new InputError('bad_plan');
  const found = [];
  const add = (code, x, [text, fix]) => found.push({ code, text, fix, action: x ? x.index : null, sessionId: x && x.id ? x.id : null });
  const items = readItems(s, list, add);
  checkTimes(s, items, add);
  checkOverlaps(items, add);
  const planned = checkLoad(s, items, add);
  checkTired(s, items, add);
  checkRace(s, items, add);
  checkShoes(s, items, add);
  checkCounts(s, items, add);
  checkStreak(s, items, add);
  checkHardDays(s, items, add);
  if (s.rules) checkRules(s, items, add);
  return verdict(s, found, planned);
}

// The sessions of a plan that book something, in time order; what cannot be read is a violation.
function readItems(s, list, add) {
  const items = [];
  list.forEach((a, index) => {
    if (a && a.kind === 'note' && !a.after) return; // a note (race day) books nothing
    const x = readSession(a, index, s);
    if (x.error)
      add(x.error, { index, id: typeof a?.id === 'string' ? a.id : null }, [
        'This session could not be read: it needs a day, a start time, an activity and minutes.',
        'send day (YYYY-MM-DD), start (ISO 8601 with offset), activity, minutes',
      ]);
    else if (x.activity === null)
      add('unknown_activity', x, [`"${String(x.raw)}" is not an activity this app knows.`, `use one of: ${ACTIVITIES.join(', ')}`]);
    else if (x.activity !== 'rest') items.push(x);
  });
  return items.sort((a, b) => a.start.mic - b.start.mic || a.index - b.index);
}

// Each session on its own: its length, the window, the calendar, stopped usual times and the memory keys it cites.
function checkTimes(s, items, add) {
  // The window: 7 local days starting today (with rules, the home week); today only from an hour after now, and done by 22:00.
  const w = {
    end: atDay(s.today + s.days, s.offOf(s.today + s.days)).mic,
    earliest: s.now.mic + TODAY_LEAD_MIN * US_MIN,
    todayEnd: atDay(s.today, s.now.off, TODAY_END_HOUR).mic,
  };
  for (const x of items) {
    checkDuration(x, add);
    checkWindow({ s, w, x }, add);
    checkBusy(s, x, add);
    checkStopped(s, x, add);
    checkKeys(s, x, add);
  }
}

function checkDuration(x, add) {
  if (x.minutes < MIN_MINUTES)
    add('bad_duration', x, [`${what(x)} is shorter than ${MIN_MINUTES} minutes.`, `lengthen to ≥${MIN_MINUTES} min`]);
  else if (x.minutes > MAX_MINUTES)
    add('bad_duration', x, [`${what(x)} is longer than ${MAX_MINUTES} minutes.`, `shorten to ≤${MAX_MINUTES} min`]);
}

function checkWindow({ s, w, x }, add) {
  if (x.start.mic < s.now.mic)
    add('outside_window', x, [`${what(x)} is in the past.`, `move to ${hhmm({ mic: w.earliest, off: s.now.off })} or later`]);
  else if (x.start.mic >= w.end)
    add('outside_window', x, [
      `${what(x)} is outside the ${s.days} days that start today.`,
      `move to ${dayISO(s.today + s.days - 1)} or earlier`,
    ]);
  else if (x.start.mic < w.earliest)
    add('outside_window', x, [
      `${what(x)} starts too soon to get ready for.`,
      `move to ${hhmm({ mic: w.earliest, off: s.now.off })} or later`,
    ]);
  else if (x.day === s.today && x.end.mic > w.todayEnd)
    add('outside_window', x, [`${what(x)} would end too late tonight.`, `end by ${TODAY_END_HOUR}:00 or move to tomorrow`]);
}

function checkBusy(s, x, add) {
  const busy = s.calendar.find((b) => b.start.mic < x.end.mic && x.start.mic < b.end.mic);
  if (busy)
    add('calendar_conflict', x, [
      `${what(x)} overlaps ${busy.title ? `"${busy.title}"` : 'something'} on your calendar.`,
      `move after ${hhmm({ mic: busy.end.mic, off: s.now.off })}`,
    ]);
}

function checkStopped(s, x, add) {
  if (!isStopped(s.stopped, x.activity, weekdayOf(x.day), hourOf(x.start))) return;
  const hit = s.stopped.find(
    (y) => y.activity === (x.activity === 'long_run' ? 'run' : x.activity) && y.weekday === weekdayOf(x.day) && y.hour === hourOf(x.start),
  );
  add('stopped_slot', x, [
    `You asked me not to plan ${dayName(x.day)} ${clock(hit.hour)} ${hit.activity === 'other' ? hit.label || 'sessions' : PLURAL[hit.activity]}.`,
    'move to another hour or remove this session',
  ]);
}

function checkKeys(s, x, add) {
  for (const key of x.basedOn) {
    if (s.stoppedKeys.includes(key))
      add('stopped_memory_key', x, [`${what(x)} leans on a habit you asked to stop.`, 'remove this session']);
    else if (!s.memoryKeys.includes(key))
      add('unknown_memory_key', x, [`${what(x)} cites a memory that is not there.`, 'remove that key from basedOn']);
  }
}

function checkOverlaps(items, add) {
  items.forEach((x, i) => {
    const next = items[i + 1];
    if (next && next.start.mic < x.end.mic)
      add('overlap', next, [`${what(next)} starts before ${what(x)} ends.`, `move after ${hhmm(x.end)}`]);
  });
}

// Weekly load against the person's usual: at most 110% of the larger of last week and the 4-week average, and 1.3 times that average.
// A week whose sessions are all at the shortest length (20 minutes) is never asked to shrink further. Returns the planned load.
function checkLoad(s, items, add) {
  const planned = pySum(items.map((x) => (s.unit === 'minutes' ? x.minutes : x.effort * x.minutes)));
  if (s.loadCap !== null && planned > s.loadCap * LOAD_SLACK && items.some((x) => x.minutes > MIN_SESSION)) {
    const perMinute = s.unit === 'minutes' ? 1 : planned / Math.max(1, pySum(items.map((x) => x.minutes)));
    add('load_over_cap', null, [
      'This week adds up to more than your body is used to.',
      `shorten the week by ${Math.ceil((planned - s.loadCap) / perMinute)} min in total`,
    ]);
  }
  return planned;
}

// Readiness: after poor sleep or a raised resting heart rate, nothing hard today or tomorrow.
function checkTired(s, items, add) {
  if (!s.tired.length) return;
  for (const x of items) {
    if (x.day <= s.today + TOMORROW && x.effort >= HARD_EFFORT)
      add('hard_when_tired', x, [`${what(x)} is a hard one, and ${s.tired.map((k) => TIRED_WORDS[k]).join(' and ')}.`, 'make it easy']);
  }
}

// Race: nothing on race day or the day before, and shorter runs in the 10 days before.
function checkRace(s, items, add) {
  if (s.raceDate === null) return;
  for (const x of items) {
    const toRace = s.raceDate - x.day;
    if (toRace === 0) add('race_day_session', x, ['Race day is for the race alone.', 'remove this session']);
    else if (toRace === DAY_BEFORE_RACE) add('no_rest_before_race', x, ['The day before your race is a rest day.', 'remove this session']);
    else if (toRace > 0 && toRace <= TAPER_DAYS && isRun(x.activity)) checkTaper(s, x, add);
  }
}

function checkTaper(s, x, add) {
  const runMinutes = [...s.week.values()].filter((u) => u.activity === 'run' && u.minutes !== null).map((u) => u.minutes);
  const wd = weekdayOf(x.day);
  const usual = s.week.get(wd);
  const base =
    usual && usual.activity === 'run' && usual.minutes !== null
      ? usual.minutes * (wd === s.long ? TAPER_LONG_SHARE : TAPER_SHARE)
      : runMinutes.length
        ? pyMedian(runMinutes) * TAPER_SHARE
        : null;
  const limit = base === null ? TAPER_RUN_MAX_MIN : Math.max(MIN_SESSION, pyRound(base));
  if (x.minutes > limit) add('taper_too_long', x, [`${what(x)} is too long this close to your race.`, `shorten to ≤${limit} min`]);
}

// Shoes: no long runs in a worn-out pair, and two short easy runs to break a new pair in.
function checkShoes(s, items, add) {
  let brokenIn = 0;
  for (const x of items.filter((y) => isRun(y.activity))) {
    const arrived = s.newPairArrives !== null && x.day > s.newPairArrives;
    if (s.shoe && s.shoe.status === 'replace' && !arrived && x.minutes > WORN_RUN_MAX_MIN) {
      add('worn_shoes_long_run', x, [
        `${what(x)} is too long for shoes this worn.`,
        `shorten to ≤${WORN_RUN_MAX_MIN} min or switch to ride`,
      ]);
    } else if (arrived && brokenIn < BREAK_IN_RUNS) {
      checkBreakIn(x, add);
      brokenIn += 1;
    }
  }
}

function checkBreakIn(x, add) {
  if (x.minutes > BREAK_IN_MIN)
    add('break_in_too_long', x, [`${what(x)} is too long for a first run in new shoes.`, `shorten to ≤${BREAK_IN_MIN} min`]);
  if (x.effort > EASY_EFFORT) add('break_in_not_easy', x, [`${what(x)} should be easy while your new shoes break in.`, 'make it easy']);
}

// Sessions: at most the usual training days plus one, or 3 while there is less than two weeks of history.
// Minutes: no more than the usual week after a heavy 7 days, and no more than 1.1 times it otherwise.
function checkCounts(s, items, add) {
  if (items.length > s.maxSessions) {
    const extra = items.length - s.maxSessions;
    add('too_many_sessions', null, [
      `This week has ${items.length} sessions, and ${s.maxSessions} is the most that fits you for now.`,
      `remove ${extra} ${extra === 1 ? 'session' : 'sessions'}`,
    ]);
  }
  const totalMinutes = items.reduce((sum, x) => sum + x.minutes, 0);
  if (s.minutes.limit !== null && totalMinutes > s.minutes.limit) {
    add('too_many_minutes', null, [
      `This week adds up to ${pyRound(totalMinutes)} minutes, and ${s.minutes.limit} is the most that fits you for now.`,
      `shorten the week by ${Math.ceil(totalMinutes - s.minutes.limit)} min in total`,
    ]);
  }
}

// Rest: no more days in a row than the usual week has.
function checkStreak(s, items, add) {
  const days = [...new Set(items.map((x) => x.day))].sort((a, b) => a - b);
  let run = 0;
  days.forEach((d, i) => {
    run = i && d === days[i - 1] + 1 ? run + 1 : 1;
    if (run === s.streak + 1)
      add(
        'too_many_days_in_a_row',
        items.find((it) => it.day === d),
        [`${dayName(d)} would be day ${run} in a row without a rest.`, 'remove this session or move it after a rest day'],
      );
  });
}

// Hard days side by side only where the usual week has them.
function checkHardDays(s, items, add) {
  const hardDays = new Map();
  for (const x of items) if (x.effort >= HARD_EFFORT && !hardDays.has(x.day)) hardDays.set(x.day, x);
  const usuallyHard = (d) => {
    const u = s.week.get(weekdayOf(d));
    return Boolean(u && u.effort !== null && u.effort >= HARD_EFFORT);
  };
  for (const [d, x] of hardDays) {
    if (hardDays.has(d - 1) && !(usuallyHard(d) && usuallyHard(d - 1)))
      add('back_to_back_hard', x, [`${what(x)} is hard and so is the day before.`, 'make it easy or move it a day later']);
  }
}

function verdict(s, found, planned) {
  found.sort((a, b) => (a.action ?? WEEK_ORDER) - (b.action ?? WEEK_ORDER));
  const where = (v) => ({ ...(v.action === null ? {} : { action: v.action }), ...(v.sessionId ? { sessionId: v.sessionId } : {}) });
  return {
    pass: found.length === 0,
    violations: found.map((v) => ({ code: v.code, text: v.text, ...(v.sessionId ? { sessionId: v.sessionId } : {}) })),
    hints: found.map((v) => ({ code: v.code, ...where(v), fix: v.fix })),
    load: { unit: s.unit, planned: pyRound(planned), cap: s.loadCap },
  };
}

// The person's rules: nothing on a rest day or a day out, home sessions within their hours and length, and no day at
// home with time to train left without one, except today once it is done: then no second one.
function checkRules(s, items, add) {
  for (const x of items) checkRuleDay(s, x, add);
  for (const d of s.homeWeek.days) {
    if (d.first === null || isDone(s.home, d.day) || items.some((x) => x.day === d.day && x.activity === 'strength')) continue;
    add('home_day_missing', null, [
      `${dayName(d.day)} is a day at home, and every day at home has a workout.`,
      `add a ${s.rules.session.max}-minute strength session on ${dayISO(d.day)} at ${hhmm({ mic: d.first, off: s.offOf(d.day) })}`,
    ]);
  }
}

function checkRuleDay(s, x, add) {
  const kind = kindOf(s.rules, s.dayKinds, x.day);
  if (kind === 'rest') add('rest_day_rule', x, [`${dayName(x.day)} is a day you never train.`, 'remove this session']);
  else if (kind === 'out')
    add('out_day_rule', x, [`You are out on ${dayName(x.day)}, so nothing is planned that day.`, 'remove this session']);
  else if (x.activity !== 'strength') return;
  else if (isDone(s.home, x.day)) add('home_day_done', x, ["Today's strength session is already done.", 'remove this session']);
  else checkHomeSession(s, x, add);
}

function checkHomeSession(s, x, add) {
  const r = s.rules;
  const minute = (x.start.mic - atDay(x.day, s.offOf(x.day)).mic) / US_MIN;
  if (minute < r.window.from || minute > r.window.to)
    add('outside_rule_hours', x, [
      `${what(x)} starts outside the hours you allow.`,
      `start between ${ruleTime(r.window.from)} and ${ruleTime(r.window.to)}`,
    ]);
  if (x.minutes < r.session.min || x.minutes > r.session.max)
    add('session_length_rule', x, [`${what(x)} is not ${r.session.min} to ${r.session.max} minutes long.`, `make it ${r.session.max} min`]);
}

const ruleTime = (minutes) => clock(Math.floor(minutes / MINUTES_PER_HOUR), minutes % MINUTES_PER_HOUR);

/**
 * Calendar conflicts and overlaps of a week: [{ code, action, id, start, end, text, fix }].
 * @param {{ plan?: ProposedPlan, now?: string, calendar?: BusyInput[], busy?: BusyInput[] } & ProposedPlan} args
 * @returns {{ conflicts: Conflict[] }}
 */
export function checkWeek(args) {
  const list = listOf(args);
  if (!Array.isArray(list)) throw new InputError('bad_plan');
  const first = list.find((a) => a && typeof (a.after?.start ?? a.start) === 'string' && (a.after?.start ?? a.start).length > 5);
  const now = parseDT(args.now ?? first?.after?.start ?? first?.start ?? '1970-01-01T00:00:00Z');
  const s = { now, week: new Map() };
  const calendar = (args.calendar ?? args.busy ?? []).map((b) => ({
    start: parseDT(b.start),
    end: parseDT(b.end),
    title: typeof b.title === 'string' ? b.title : null,
  }));
  const items = [];
  list.forEach((a, index) => {
    if (a && a.kind === 'note' && !a.after) return;
    const x = readSession(a, index, s);
    if (!x.error && x.activity !== 'rest') items.push(x);
  });
  items.sort((a, b) => a.start.mic - b.start.mic || a.index - b.index);
  const conflicts = [];
  const at = (mic) => isoDT({ mic, off: now.off });
  items.forEach((x, i) => {
    for (const b of calendar) {
      if (b.start.mic < x.end.mic && x.start.mic < b.end.mic) {
        conflicts.push({
          code: 'calendar_conflict',
          action: x.index,
          id: x.id,
          title: b.title,
          start: at(b.start.mic),
          end: at(b.end.mic),
          text: `${what(x)} overlaps ${b.title ? `"${b.title}"` : 'something'} on your calendar.`,
          fix: `move after ${hhmm({ mic: b.end.mic, off: now.off })}`,
        });
      }
    }
    const next = items[i + 1];
    if (next && next.start.mic < x.end.mic) {
      conflicts.push({
        code: 'overlap',
        action: next.index,
        id: next.id,
        title: null,
        start: at(x.start.mic),
        end: at(x.end.mic),
        text: `${what(next)} starts before ${what(x)} ends.`,
        fix: `move after ${hhmm(x.end)}`,
      });
    }
  });
  return { conflicts };
}
