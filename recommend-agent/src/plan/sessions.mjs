// A proposed session read into the values the checks use.
import { InputError, dayOf, addUs, US_MIN, parseDT, atDay, parseDay, weekdayOf, WEEKDAY_NAMES } from '../pytime.mjs';
import { INTENSITIES, activityOf, ACTIVITIES } from '../memory.mjs';
import { EFFORT_OF } from './situation.mjs';
import { intensityOf } from '../workouts.mjs';
import { NOUN } from './words.mjs';

/** @import { ProposedSession, ReadSession, ReadingContext } from '../types.mjs' */

const LAST_HOUR = 23; // an HH:MM start is at most 23:59
const LAST_MINUTE = 59;

/**
 * One proposed session { id?, day, start, minutes, activity, intensity?, basedOn? } (start: ISO with offset, or HH:MM on `day`),
 * or a calendar action { after: { start, end, activityType } }, as { index, start, end, day, minutes, activity, effort } or { index, error }.
 * @param {ProposedSession} a
 * @param {number} index
 * @param {ReadingContext} s
 * @returns {ReadSession}
 */
export function readSession(a, index, s) {
  if (!a || typeof a !== 'object') return { index, error: 'invalid_session' };
  try {
    return sessionOf(a, index, s) ?? { index, error: 'invalid_session' };
  } catch (e) {
    if (e instanceof InputError) return { index, error: 'invalid_session' };
    throw e;
  }
}

// The session read as readSession describes it, or null when it is not a session.
function sessionOf(a, index, s) {
  const basedOn = Array.isArray(a.basedOn) ? a.basedOn.filter((k) => typeof k === 'string') : [];
  const read = a.after && typeof a.after === 'object' ? readCalendarAction(a.after) : readOwnSession(a, s);
  if (read === null || !Number.isFinite(read.minutes) || read.minutes < 0) return null;
  const { minutes, activity, raw } = read;
  const start = { mic: read.start.mic, off: s.offOf?.(dayOf({ mic: read.start.mic, off: s.now.off })) ?? s.now.off };
  const intensity = a.intensity === 'moderate' ? 'steady' : (a.intensity ?? null);
  if (intensity !== null && !INTENSITIES.includes(intensity)) return null;
  const day = dayOf(start);
  const effort = effortOf(s, { day, intensity, activity });
  return {
    index,
    id: typeof a.id === 'string' ? a.id : null,
    start,
    end: addUs(start, minutes * US_MIN),
    day,
    minutes,
    activity,
    raw,
    effort,
    basedOn,
  };
}

function readCalendarAction(after) {
  const start = parseDT(after.start);
  return {
    start,
    minutes: (parseDT(after.end).mic - start.mic) / US_MIN,
    raw: after.activityType,
    activity: activityOf(after.activityType),
  };
}

// { day, start, minutes, activity }: start is ISO with an offset, or HH:MM on `day`. Null when the HH:MM or the day is wrong.
function readOwnSession(a, s) {
  const raw = a.activity;
  const activity = ACTIVITIES.includes(raw) ? raw : null;
  const minutes = Number(a.minutes);
  const t = typeof a.start === 'string' ? /^(\d{1,2}):(\d\d)$/.exec(a.start.trim()) : null;
  if (t && (+t[1] > LAST_HOUR || +t[2] > LAST_MINUTE)) return null;
  const start = t ? atDay(parseDay(a.day), s.offOf?.(parseDay(a.day)) ?? s.now.off, +t[1], +t[2]) : parseDT(a.start);
  if (!t && a.day !== undefined && a.day !== null && parseDay(a.day) !== dayOf(start)) return null;
  return { start, minutes, raw, activity };
}

// The effort of a session: its usual effort when the intensity matches the usual one, else the intensity's own.
function effortOf(s, { day, intensity, activity }) {
  const usual = s.week.get(weekdayOf(day));
  const usualEffort = usual && usual.effort !== null ? usual.effort : null;
  if (intensity === null) return activity === 'other' ? EFFORT_OF.steady : (usualEffort ?? EFFORT_OF.steady); // `other` without an intensity is steady
  return usualEffort !== null && intensityOf(usualEffort) === intensity ? usualEffort : EFFORT_OF[intensity];
}

/**
 * @param {number} day
 * @returns {string}
 */
export const dayName = (day) => WEEKDAY_NAMES[weekdayOf(day)];
/**
 * @param {ReadSession} x
 * @returns {string} "Tuesday's run"
 */
export const what = (x) => `${dayName(x.day)}'s ${NOUN[x.activity] ?? 'session'}`;
