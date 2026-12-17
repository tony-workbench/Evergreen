// What the rules know about the person right now: the usual week, the load, readiness, shoes, race and rules.
import { InputError, dayOf, parseDay, parseDT, dayISO, isoDT, atDay, US_MIN } from '../pytime.mjs';
import { readMemory, readStopped, activityOf, slotMatches, labelOf } from '../memory.mjs';
import {
  DAYS,
  WORN_RUN_MAX_MIN,
  signals,
  usualWeek,
  longDay,
  tiredSignals,
  sessionLimit,
  minutesBudget,
  SLEEP_DROP_MIN,
  RHR_RISE,
  LOAD_GROWTH,
  ACWR_MAX,
  TODAY_LEAD_MIN,
  TODAY_END_HOUR,
  MIN_SESSION,
} from '../workouts.mjs';
import { readHistory } from '../history.mjs';
import { pyRound } from '../pynum.mjs';
import { condition, KM_PER_MILE, DEFAULT_LIFE_KM, REPLACE_AT, WORN_AT } from '../condition.mjs';
import { readRules, readDayKinds } from '../rules.mjs';
import { homeContextOf, homeWeek, offOf, stretchesOn } from '../homeweek.mjs';

/** @import { FreeSlot, PlanInput, Situation } from '../types.mjs' */

export const DAY_START_HOUR = 6; // free time is looked for between 06:00 and 21:00
export const DAY_END_HOUR = 21;
export const EFFORT_OF = { easy: 3, steady: 5, hard: 7 };
const RACE_GOAL = /race|marathon|\b\d+ ?k\b|triathlon/i;
const finite = (v) => (Number.isFinite(v) ? v : null);
export const MINUTES_PER_HOUR = 60;
const PERCENT = 100;
const WEEK_LENGTH = 7; // days in a week
const MIN_STREAK = 3; // with a usual week from history, at least this many training days in a row are allowed
const DEFAULT_STREAK = 6; // otherwise at most this many before a rest day
const DAILY_PER_WEEK = 6; // more workouts a week than this (from memory): every day may be a training day
const DATE_LENGTH = 10; // "YYYY-MM-DD"

// The longest run of training days in a row in a repeating week.
function longestStreak(weekdays) {
  const on = new Set(weekdays);
  if (on.size >= 7) return 7;
  let best = 0;
  for (let start = 0; start < 7; start += 1) {
    let n = 0;
    while (n < 7 && on.has((start + n) % 7)) n += 1;
    best = Math.max(best, n);
  }
  return best;
}

/**
 * Everything the rules need to know about the person right now, from { now, tz?, memory?, calendar?, stopped?, shoes?, raceDate?, newPairArrives?, history? }.
 * @param {PlanInput} ctx
 * @returns {Situation}
 */
export function situation(ctx) {
  if (!ctx || typeof ctx !== 'object') throw new InputError('bad_context');
  const now = nowOf(ctx);
  const mem = readMemory(ctx.memory);
  const calendar = readCalendar(ctx);
  const stopped = readStopped(ctx.stopped, mem);
  const stoppedKeys = stoppedKeysOf(ctx, mem, stopped);
  const s = {
    now,
    today: dayOf(now),
    mem,
    calendar,
    stopped,
    stoppedKeys,
    memoryKeys: mem.keys.filter((k) => !stoppedKeys.includes(k)),
    ws: null,
    week: new Map(),
    long: null,
    days: DAYS,
    offOf: () => now.off,
  };
  const slots = mem.slots.filter((x) => !stoppedKeys.includes(x.key));
  if (ctx.history) usualFromHistory(s, ctx.history, slots);
  else usualFromMemory(s, slots);
  s.shoe = null;
  const shoe = shoeOf(ctx, s);
  if (shoe) s.shoe = { ...shoe, longestRunMin: shoe.status === 'replace' ? WORN_RUN_MAX_MIN : null };
  s.newPairArrives = dayOrNull(ctx.newPairArrives ?? ctx.shoes?.newPairArrives);
  s.raceDate = dayOrNull(ctx.raceDate ?? raceGoalDate(mem));
  applyRules(s, ctx);
  return s;
}

const dayOrNull = (v) => (v === undefined || v === null ? null : parseDay(String(v).slice(0, DATE_LENGTH)));
const readCalendar = (ctx) =>
  (ctx.calendar ?? ctx.busy ?? []).map((b) => ({
    start: parseDT(b.start),
    end: parseDT(b.end),
    title: typeof b.title === 'string' ? b.title : null,
  }));

// `now`, moved to the context's own UTC offset when it names one (tz: "+05:30").
function nowOf(ctx) {
  const now = parseDT(ctx.now);
  const tz = typeof ctx.tz === 'string' && /^[+-]\d\d:?\d\d$/.test(ctx.tz) ? parseDT(`2000-01-01T00:00:00${ctx.tz}`).off : null;
  return tz !== null ? { mic: now.mic, off: tz } : now;
}

function stoppedKeysOf(ctx, mem, stopped) {
  const given = Array.isArray(ctx.stoppedKeys) ? ctx.stoppedKeys.filter((k) => typeof k === 'string') : [];
  return [...new Set([...mem.stoppedKeys, ...stopped.map((x) => x.key).filter(Boolean), ...given])];
}

function raceGoalDate(mem) {
  const goal = mem.rows.find(
    (r) => r.kind === 'goal' && r.data && RACE_GOAL.test(String(r.data.what ?? '')) && /^\d{4}-\d\d-\d\d/.test(String(r.data.date ?? '')),
  );
  return goal ? goal.data.date : null;
}

// The usual week and the load numbers from the workout history.
function usualFromHistory(s, history, slots) {
  const [ws, days] = readHistory(history, s.now);
  const sig = signals(ws, days, s.now);
  const week = usualWeek(ws, s.now);
  s.ws = ws;
  s.long = longDay(week);
  for (const [wd, u] of week) s.week.set(wd, usualDay(u, wd, slots));
  Object.assign(s, {
    unit: 'effort-minutes',
    load7: sig.load7,
    loadUsual: sig.loadWeeklyAvg28,
    loadCap: sig.loadCap > 0 ? sig.loadCap : null,
    tired: tiredSignals(sig),
  });
  s.usualDays = s.week.size;
  s.streak = s.week.size ? Math.max(MIN_STREAK, longestStreak([...s.week.keys()])) : DEFAULT_STREAK;
  s.maxSessions = sessionLimit(ws, week, s.now, s.mem);
  s.minutes = minutesBudget(ws, s.now, s.mem, week);
}

function usualDay(u, wd, slots) {
  const act = activityOf(u.activityType);
  const slot = [...slots].reverse().find((x) => x.weekday === wd && slotMatches(x, u.activityType));
  return {
    activity: act,
    minutes: u.minutes,
    hour: slot ? slot.hour : u.hour,
    effort: u.effort,
    key: slot ? slot.key : null,
    label: act === 'other' ? (slot && slot.label) || labelOf(u.activityType) : null,
  };
}

// No workout history to count: memory rows carry the numbers, in minutes.
function usualFromMemory(s, slots) {
  for (const x of slots)
    s.week.set(x.weekday, { activity: x.activity, minutes: x.minutes, hour: x.hour, effort: null, key: x.key, label: x.label });
  const runs = [...s.week].filter(([, u]) => u.activity === 'run' && u.minutes !== null);
  for (const [wd, u] of runs) if (s.long === null || u.minutes > s.week.get(s.long).minutes) s.long = wd;
  const volume = s.mem.first('weekly_volume')?.data;
  s.tired = tiredFromMemory(s.mem);
  Object.assign(s, loadFromMemory(s.mem, volume));
  const perWeek = finite(volume?.workoutsPerWeek);
  s.usualDays = perWeek !== null ? Math.ceil(perWeek) : s.week.size || null;
  s.streak = perWeek !== null && perWeek > DAILY_PER_WEEK ? WEEK_LENGTH : DEFAULT_STREAK;
  s.maxSessions = sessionLimit([], s.week, s.now, s.mem);
  s.minutes = minutesBudget([], s.now, s.mem, s.week);
}

function tiredFromMemory(mem) {
  const sleep = mem.first('sleep')?.data;
  const rhr = mem.first('resting_hr')?.data;
  const tired = [];
  if (
    finite(sleep?.hours7d) !== null &&
    finite(sleep?.hours28d) !== null &&
    sleep.hours7d * MINUTES_PER_HOUR < sleep.hours28d * MINUTES_PER_HOUR - SLEEP_DROP_MIN
  )
    tired.push('sleep');
  if (finite(rhr?.bpm7d) !== null && finite(rhr?.bpm28d) !== null && rhr.bpm7d > rhr.bpm28d + RHR_RISE) tired.push('resting_hr');
  return tired;
}

function loadFromMemory(mem, volume) {
  const load = mem.first('load')?.data;
  const load7 = finite(load?.minutes7d);
  const usual = load7 !== null && load?.ratioToUsual > 0 ? load7 / load.ratioToUsual : finite(volume?.minutesPerWeek);
  const cap = usual !== null && usual > 0 ? pyRound(Math.min(LOAD_GROWTH * Math.max(load7 ?? 0, usual), ACWR_MAX * usual)) : null;
  return {
    unit: 'minutes',
    load7: load7 === null ? null : pyRound(load7),
    loadUsual: usual === null ? null : pyRound(usual),
    loadCap: cap,
  };
}

// The running shoes: from the purchase date and the history, or from the miles given or the gear memory row.
function shoeOf(ctx, s) {
  if (ctx.shoes && typeof ctx.shoes === 'object' && s.ws && ctx.shoes.boughtOn) {
    const c = condition(s.ws, { boughtOn: dayOrNull(ctx.shoes.boughtOn), startMiles: Number(ctx.shoes.startMiles ?? 0) }, s.now);
    return { status: c.status, percentLife: c.percentLife, miles: c.miles };
  }
  const gear = s.mem.rows.find((r) => r.kind === 'gear' && r.data && /shoe/i.test(String(r.data.item ?? '')) && Number.isFinite(r.data.km));
  const miles =
    ctx.shoes && Number.isFinite(Number(ctx.shoes.miles ?? ctx.shoes.startMiles))
      ? Number(ctx.shoes.miles ?? ctx.shoes.startMiles)
      : gear
        ? gear.data.km / KM_PER_MILE
        : null;
  if (miles === null) return null;
  const share = (miles * KM_PER_MILE) / DEFAULT_LIFE_KM;
  return {
    status: share >= REPLACE_AT ? 'replace' : share >= WORN_AT ? 'worn' : 'fresh',
    percentLife: pyRound(share * PERCENT),
    miles: pyRound(miles),
  };
}

/**
 * With the person's rules, every day at home with time to train gets one session, so the limits that come from the
 * usual week (how many sessions, how many minutes, how many days in a row) never stand in its way. The window is then
 * the home week: the seven days from today, or through next Sunday when today is Sunday, each day at its own UTC offset.
 */
function applyRules(s, ctx) {
  s.rules = readRules(ctx.rules);
  if (!s.rules) return;
  s.dayKinds = readDayKinds(ctx.dayKinds);
  s.home = homeContextOf(ctx, { now: s.now, calendar: s.calendar, rules: s.rules, dayKinds: s.dayKinds });
  s.homeWeek = homeWeek(s.home);
  s.days = s.homeWeek.days.length;
  s.offOf = (day) => offOf(s.home, day);
  const n = s.homeWeek.trainingDays;
  const minutes = n * s.rules.session.max;
  s.maxSessions = Math.max(s.maxSessions, n);
  if (s.minutes.limit !== null) s.minutes = { ...s.minutes, limit: Math.max(s.minutes.limit, minutes) };
  if (s.loadCap !== null) s.loadCap = Math.max(s.loadCap, s.unit === 'minutes' ? minutes : minutes * EFFORT_OF.steady);
  s.streak = Math.max(DAYS, s.days);
}

/**
 * The free stretches of one day between 06:00 and 21:00, at least 20 minutes long. Today: from an hour after `now`, until 22:00.
 * @param {Situation} s
 * @param {number} dayNum
 * @returns {FreeSlot[]}
 */
export function freeOn(s, dayNum) {
  if (s.rules)
    return stretchesOn(s.home, dayNum).map((x) => ({
      day: dayISO(dayNum),
      start: isoDT({ mic: x.a, off: s.offOf(dayNum) }),
      end: isoDT({ mic: x.b, off: s.offOf(dayNum) }),
    }));
  const today = dayNum === s.today;
  let from = Math.max(atDay(dayNum, s.now.off, DAY_START_HOUR).mic, today ? s.now.mic + TODAY_LEAD_MIN * US_MIN : 0);
  const to = atDay(dayNum, s.now.off, today ? TODAY_END_HOUR : DAY_END_HOUR).mic;
  const out = [];
  const push = (a, b) => {
    if (b - a >= MIN_SESSION * US_MIN)
      out.push({ day: dayISO(dayNum), start: isoDT({ mic: a, off: s.now.off }), end: isoDT({ mic: b, off: s.now.off }) });
  };
  for (const b of [...s.calendar].sort((x, y) => x.start.mic - y.start.mic)) {
    if (b.end.mic <= from || b.start.mic >= to) continue;
    push(from, Math.min(b.start.mic, to));
    from = Math.max(from, b.end.mic);
  }
  if (from < to) push(from, to);
  return out;
}
