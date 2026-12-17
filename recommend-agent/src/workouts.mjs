// The next 7 days of workouts from health history, shoe wear and memory, by rules alone:
// the usual week (last 4 weeks, memory slots set the hour) -> race taper -> readiness -> shoe rules -> weekly load limit -> calendar.
import { dayISO, hourOf, minuteOf, isoDT } from './pytime.mjs';
import { activityOf } from './memory.mjs';
import { intensityOf } from './week/signals.mjs';
import { sentence, summaryReasons, suggestions, sessionReasons, nounOf, citations } from './week/words.mjs';
import { parseRequest, build } from './week/build.mjs';

/** @import { PlanInput, PlannedSession, Reason, RecommendedWeek, Session } from './types.mjs' */

export {
  DAYS,
  LOAD_GROWTH,
  ACWR_MAX,
  SLEEP_DROP_MIN,
  RHR_RISE,
  MIN_SESSION,
  HARD_EFFORT,
  EASY_EFFORT,
  effort,
  intensityOf,
  signals,
  tiredSignals,
  usualWeek,
  NEW_HISTORY_DAYS,
  NEW_MAX_SESSIONS,
  sessionLimit,
  HIGH_LOAD_RATIO,
  minutesBudget,
  longDay,
} from './week/signals.mjs';
export {
  TODAY_LEAD_MIN,
  TODAY_END_HOUR,
  TAPER_DAYS,
  WORN_RUN_MAX_MIN,
  BREAK_IN_MIN,
  TAPER_SHARE,
  TAPER_LONG_SHARE,
  DAY_BEFORE_RACE,
  TOMORROW,
  parseRequest,
  build,
} from './week/build.mjs';
export { NOUN, nounOf, sessionReasons, suggestions, citations, summaryReasons } from './week/words.mjs';

export const LONG_RUN_MIN = 60; // the longest run of the week is called long_run from this many minutes
const ACTION_POINTS = 10; // points a planned session is worth

/**
 * @param {PlannedSession} s
 * @returns {string}
 */
export const actionId = (s) => `wk-${dayISO(s.date)}-${s.activityType.toLowerCase()}`;
const p2 = (n) => String(n).padStart(2, '0');

/**
 * A planned session in the shared shape, or null when the shared activity list has no name for it.
 * @param {PlannedSession} s
 * @param {Reason[]} reasons
 * @returns {Session | null}
 */
export function toSession(s, reasons) {
  const base = activityOf(s.activityType);
  if (s.race || base === null) return null;
  // long_run: the week's longest run, and only when it is at least an hour; a shorter one stays a run.
  const activity = base === 'run' && s.minutes >= LONG_RUN_MIN && s.tags.some((t) => t.code === 'long_run') ? 'long_run' : base;
  return {
    id: `ses-${dayISO(s.date)}-${activity}-${p2(hourOf(s.start))}${p2(minuteOf(s.start))}`,
    day: dayISO(s.date),
    start: isoDT({ mic: Math.floor(s.start.mic / 1e6) * 1e6, off: s.start.off }), // whole seconds, as the shared session shape asks
    minutes: s.minutes,
    activity,
    intensity: intensityOf(s.effort),
    reason: sentence(reasons),
    basedOn: s.basedOn ?? [],
  };
}

/**
 * The week by rules alone. `sessions` is the plan in the shared shape; `reasons` holds each session's reasons by id as
 * [{ code, text }]; `actions` is the same week in the shape the app's calendar code reads.
 * @param {PlanInput} args
 * @param {number} [firstDay]
 * @returns {RecommendedWeek}
 */
export function recommendWeek(args, firstDay = 0) {
  const req = parseRequest(args);
  const plan = build(req, firstDay);
  const ids = plan.sessions.map(actionId);
  const week = { createdAt: isoDT(req.now), sessions: [], reasonsById: {}, notes: [] };
  const actions = plan.sessions.map((s, i) => weekAction(s, ids[i], week));
  const summary = summaryReasons(plan);
  return {
    sessions: week.sessions,
    reasons: week.reasonsById,
    notes: week.notes,
    summary: sentence(summary),
    summaryReasons: summary,
    signals: plan.signals,
    actions,
    suggestions: suggestions(req, plan, ids, firstDay),
    memoryUsed: [...new Set(week.sessions.flatMap((x) => x.basedOn))],
    memorySource: plan.memorySource,
    historySource: plan.historySource,
    live: false,
    source: 'rules',
    condition: plan.condition,
    ...(plan.home ? { homeWeek: plan.home } : {}),
  };
}

// One planned session as a calendar action; its shared session, reasons and race note go into `week`.
function weekAction(s, id, week) {
  const reasons = sessionReasons(s);
  const session = toSession(s, reasons);
  if (session) {
    week.sessions.push(session);
    week.reasonsById[session.id] = reasons;
  }
  if (s.race) week.notes.push({ day: dayISO(s.date), code: 'race_day', text: reasons[0].text });
  return {
    id,
    kind: s.race ? 'note' : 'addWorkout',
    sessionId: session ? session.id : null,
    title: s.race ? 'Race day' : `Planned a ${s.minutes}-minute ${nounOf(s.activityType)}`,
    planItemId: id,
    after: s.race ? null : { start: isoDT(s.start), end: isoDT(s.end), activityType: s.activityType },
    reason: sentence(reasons),
    reasons,
    points: s.race ? null : ACTION_POINTS,
    createdAt: week.createdAt,
    rules: s.tags.map((t) => t.code),
    basedOn: s.basedOn ?? [],
    intensity: s.race ? null : intensityOf(s.effort),
    evidence: citations(s),
  };
}
