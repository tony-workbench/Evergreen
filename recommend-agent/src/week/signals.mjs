// What the history says: load, readiness, the usual week, and how much a week may hold.
import { pySum, pyRound, pyMean, pyFloat, pyMedian } from '../pynum.mjs';
import { US_DAY, dayOf, weekdayOf, hourOf } from '../pytime.mjs';

/** @import { DailySummary, Instant, Memory, MinutesBudget, Signals, UsualWeek, Workout } from '../types.mjs' */

export const DAYS = 7; // the week is 7 local days starting today
export const LOAD_GROWTH = 1.1; // at most 110% of the larger of last week and the 4-week average
export const ACWR_MAX = 1.3; // and at most 1.3 times the 4-week weekly average
export const SLEEP_DROP_MIN = 30; // 7-day sleep this far under the 28-day average: ease off
export const RHR_RISE = 3; // 7-day resting heart rate this far over the 28-day average: ease off
export const MIN_SESSION = 20;
export const HARD_EFFORT = 6;
export const EASY_EFFORT = 4;

/**
 * Effort 1-10: the logged effort, else an estimate from average heart rate, else 5.
 * @param {{ effort?: number | null, avgHeartRate?: number | null }} w
 * @returns {number}
 */
export function effort(w) {
  // shortcut: the estimate takes 90 to 180 beats a minute as effort 1 to 10 for everyone. Replace with the person's own
  // heart-rate zones when the app has their highest heart rate.
  if (w.effort) return Number(w.effort);
  const hr = w.avgHeartRate;
  return hr ? Math.max(1, Math.min(10, 1 + (hr - 90) / 10)) : 5;
}
/**
 * @param {number} e
 * @returns {string}
 */
export const intensityOf = (e) => (e >= HARD_EFFORT ? 'hard' : e <= EASY_EFFORT ? 'easy' : 'steady');

/**
 * Load, sleep and resting heart rate, last 7 days against the last 28.
 * @param {Workout[]} ws
 * @param {DailySummary[]} days
 * @param {Instant} now
 * @returns {Signals}
 */
export function signals(ws, days, now) {
  const load = (rows) => pySum(rows.map((w) => effort(w) * w.durationMin));
  const load7 = load(ws.filter((w) => w.start.mic >= now.mic - 7 * US_DAY));
  const avg28 = load(ws.filter((w) => w.start.mic >= now.mic - 28 * US_DAY)) / 4;
  const cap = Math.min(LOAD_GROWTH * Math.max(load7, avg28), ACWR_MAX * avg28);
  const avg = (rows, key) => {
    const vals = rows.filter((r) => r[key]).map((r) => r[key]);
    return vals.length ? pyRound(pyMean(vals), 1) : null;
  };
  const today = dayOf(now);
  const d7 = days.filter((d) => d.date >= today - 7);
  const d28 = days.filter((d) => d.date >= today - 28);
  const sig = {
    load7: pyRound(load7),
    loadWeeklyAvg28: pyRound(avg28),
    loadRatio: avg28 ? pyRound(load7 / avg28, 2) : null,
    loadCap: pyRound(cap),
    sleep7Min: avg(d7, 'sleepMin'),
    sleep28Min: avg(d28, 'sleepMin'),
    rhr7: avg(d7, 'restingHeartRate'),
    rhr28: avg(d28, 'restingHeartRate'),
  };
  const tired = [];
  if (sig.sleep7Min && sig.sleep28Min && sig.sleep7Min < sig.sleep28Min - SLEEP_DROP_MIN) {
    tired.push(`sleep down ${pyRound(sig.sleep28Min - sig.sleep7Min)} min/night`);
  }
  if (sig.rhr7 && sig.rhr28 && sig.rhr7 > sig.rhr28 + RHR_RISE)
    tired.push(`resting HR up ${pyFloat(pyRound(sig.rhr7 - sig.rhr28, 1))} bpm`);
  sig.readiness = tired.length ? `ease off: ${tired.join(', ')}` : 'normal';
  return sig;
}

/**
 * Which readiness signals say ease off: 'sleep', 'resting_hr'.
 * @param {Signals} sig
 * @returns {string[]}
 */
export const tiredSignals = (sig) => [
  ...(sig.readiness.includes('sleep down') ? ['sleep'] : []),
  ...(sig.readiness.includes('resting HR up') ? ['resting_hr'] : []),
];

/**
 * Per weekday (Mon=0), in first-seen order: the usual activity, minutes, start hour and effort over the last 4 weeks (days used in 2+ weeks).
 * @param {Workout[]} ws
 * @param {Instant} now
 * @returns {UsualWeek}
 */
export function usualWeek(ws, now) {
  const byDay = new Map();
  for (const w of ws) {
    if (w.start.mic < now.mic - 28 * US_DAY) continue;
    const wd = weekdayOf(dayOf(w.start));
    if (!byDay.has(wd)) byDay.set(wd, []);
    byDay.get(wd).push(w);
  }
  const week = new Map();
  for (const [wd, rows] of byDay) {
    if (new Set(rows.map((r) => dayOf(r.start))).size < 2) continue;
    const counts = new Map();
    for (const r of rows) counts.set(r.activityType, (counts.get(r.activityType) ?? 0) + 1);
    let act = null;
    for (const [a, n] of counts) if (act === null || n > counts.get(act)) act = a;
    const same = rows.filter((r) => r.activityType === act);
    week.set(wd, {
      activityType: act,
      minutes: pyRound(pyMedian(same.map((r) => r.durationMin))),
      hour: pyRound(pyMedian(same.map((r) => hourOf(r.start)))),
      effort: pyMean(same.map(effort)),
      label: same[same.length - 1].label ?? '',
    });
  }
  return week;
}

export const NEW_HISTORY_DAYS = 14; // with less history than this, a week has at most NEW_MAX_SESSIONS sessions
export const NEW_MAX_SESSIONS = 3;

const finite = (v) => (Number.isFinite(v) ? v : null);

/**
 * The most training sessions a week may have: the usual training days plus one, never more than 7.
 * When memory has a weekly volume, that number is the usual, whatever weekdays the usual slots sit on. Without one, the usual
 * is the larger of the slot weekdays and the weekdays the history shows. With neither, the most is 3.
 * @param {Workout[]} ws
 * @param {ReadonlyMap<number, { minutes: number | null }>} week
 * @param {Instant} now
 * @param {Memory | null} mem
 * @returns {number}
 */
export function sessionLimit(ws, week, now, mem) {
  const perWeek = finite(mem?.first('weekly_volume')?.data?.workoutsPerWeek);
  if (perWeek !== null && perWeek >= 0) return Math.min(DAYS, Math.ceil(perWeek) + 1);
  if (mem?.slots.length) return Math.min(DAYS, Math.max(new Set(mem.slots.map((x) => x.weekday)).size, week.size) + 1);
  const first = ws.reduce((min, w) => Math.min(min, w.start.mic), Infinity);
  return ws.length && (now.mic - first) / US_DAY >= NEW_HISTORY_DAYS ? Math.min(DAYS, week.size + 1) : NEW_MAX_SESSIONS;
}

export const HIGH_LOAD_RATIO = 1.1; // last 7 days above this share of the usual week: no more minutes than usual

/**
 * The most training minutes a week may have. After a heavier 7 days than usual (ratio above 1.1): the usual weekly minutes.
 * Otherwise: 1.1 times the usual, or the minutes of the person's own usual week when that is more, so that week always fits.
 * Never under one shortest session. Memory first, else the history. -> { usual, ratio, limit }, each null when not known.
 * @param {Workout[]} ws
 * @param {Instant} now
 * @param {Memory | null} mem
 * @param {ReadonlyMap<number, { minutes: number | null }>} [week]
 * @returns {MinutesBudget}
 */
export function minutesBudget(ws, now, mem, week = new Map()) {
  const load = mem?.first('load')?.data;
  const last7 = finite(load?.minutes7d);
  let usual = finite(mem?.first('weekly_volume')?.data?.minutesPerWeek);
  if (!(usual > 0)) usual = last7 !== null && load?.ratioToUsual > 0 ? last7 / load.ratioToUsual : null;
  let ratio = usual !== null ? (finite(load?.ratioToUsual) ?? (last7 !== null ? last7 / usual : null)) : null;
  if (usual === null && ws.length) {
    const minutes = (days) => pySum(ws.filter((w) => w.start.mic >= now.mic - days * US_DAY).map((w) => w.durationMin));
    usual = minutes(28) / 4;
    ratio = usual > 0 ? minutes(7) / usual : null;
  }
  if (usual === null) return { usual: null, ratio: null, limit: null };
  const high = ratio !== null && ratio > HIGH_LOAD_RATIO;
  const sum = (rows) => rows.reduce((total, x) => total + (x.minutes ?? 0), 0);
  const usualWeekMinutes = Math.max(sum(mem?.slots ?? []), sum([...week.values()]));
  const limit = high ? pyRound(usual) : Math.max(pyRound(usual * LOAD_GROWTH), usualWeekMinutes);
  return { usual: pyRound(usual), ratio: ratio === null ? null : pyRound(ratio, 2), limit: Math.max(MIN_SESSION, limit) };
}

/**
 * The weekday of the longest usual run, or null.
 * @param {UsualWeek} week
 * @returns {number | null}
 */
export function longDay(week) {
  let best = null;
  for (const [wd, s] of week) if (s.activityType === 'Running' && (best === null || s.minutes > week.get(best).minutes)) best = wd;
  return best;
}
