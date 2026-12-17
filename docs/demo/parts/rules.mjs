// What the app works out in Swift and not in an engine: where a workout goes when a meeting lands on it
// (app/Evergreen/Agent/StandInAgent+SlotDefense.swift), the first dry hour when rain does (Weather/RainCheck.swift), and the
// free time a suggestion sits in (Model/Basis.swift).
import { HOUR, MINUTE, clock24, dayStart, isoDay } from './clock.mjs';

const EARLIER = HOUR;
const LATER = 1.5 * HOUR;
const NOTICE = 15 * MINUTE;
const SHORTEST = 15 * MINUTE;
const STEP = 5 * MINUTE;
const OPENS = 6 * HOUR;
const CLOSES = 22 * HOUR;
/** An hour this likely to rain or more is wet; one under `DRY` is dry. */
export const WET = 60;
const DRY = 30;
const RAIN_NOTICE = 30 * MINUTE;

/** @typedef {{start: number, end: number}} Span */

const byStart = (a, b) => a.start - b.start;
const overlaps = (a, b) => a.start < b.end && a.end > b.start;

/**
 * Right after the meeting, else right before it, else shorter in the biggest gap nearby.
 *
 * @param {Span} workout - Where the workout is.
 * @param {Span} meeting - What landed on it.
 * @param {Span[]} taken - Everything else that day, the meeting included.
 * @param {number} now - The time.
 * @returns {Span | null} Where it could go; null when nothing near is free.
 */
export function defendedSlot(workout, meeting, taken, now) {
  const length = workout.end - workout.start;
  const day = dayStart(workout.start);
  const earliest = Math.max(workout.start - EARLIER, now + NOTICE, day + OPENS);
  const latest = Math.min(workout.end + LATER, day + CLOSES);
  const blocks = [...taken].sort(byStart);
  const free = (slot) => slot.start >= earliest && slot.end <= latest && !blocks.some((block) => overlaps(block, slot));

  const after = { start: meeting.end, end: meeting.end + length };
  for (let block; (block = blocks.find((b) => overlaps(b, after)));) Object.assign(after, { start: block.end, end: block.end + length });
  if (free(after)) return after;

  const before = { start: meeting.start - length, end: meeting.start };
  for (let block; (block = blocks.findLast((b) => overlaps(b, before)));)
    Object.assign(before, { start: block.start - length, end: block.start });
  if (free(before)) return before;

  const gap = gaps(blocks, earliest, latest).reduce((best, one) => (one.end - one.start > best.end - best.start ? one : best), {
    start: 0,
    end: 0,
  });
  const shorter = Math.floor(Math.min(gap.end - gap.start, length) / STEP) * STEP;
  if (shorter < SHORTEST) return null;
  const start = Math.min(Math.max(workout.start, gap.start), gap.end - shorter);
  return { start, end: start + shorter };
}

function gaps(blocks, from, to) {
  const found = [];
  let cursor = from;
  for (const block of blocks.filter((b) => b.end > from && b.start < to)) {
    if (block.start > cursor) found.push({ start: cursor, end: block.start });
    cursor = Math.max(cursor, block.end);
  }
  if (cursor < to) found.push({ start: cursor, end: to });
  return found;
}

/**
 * The first stretch that day that is dry, free and long enough.
 *
 * @param {Span} workout - The workout the rain is on.
 * @param {(hour: number) => number} chance - The chance of rain at an hour of its day, in percent.
 * @param {Span[]} taken - Everything else that day.
 * @param {number} now - The time.
 * @returns {Span | null} The free part of that stretch.
 */
export function dryWindow(workout, chance, taken, now) {
  const day = dayStart(workout.start);
  const from = Math.max(day + OPENS, now + RAIN_NOTICE);
  const wet = [];
  for (let hour = OPENS / HOUR; hour < CLOSES / HOUR; hour += 1)
    if (chance(hour) >= DRY) wet.push({ start: day + hour * HOUR, end: day + (hour + 1) * HOUR });
  const blocks = [...wet, ...taken].sort(byStart);
  return gaps(blocks, from, day + CLOSES).find((gap) => gap.end - gap.start >= workout.end - workout.start) ?? null;
}

/**
 * What the calendar engine is asked for a move into a window: it picks the exact time inside.
 *
 * @param {string} id - The workout.
 * @param {Span} window - The dry, free stretch.
 * @returns {object} The intent.
 */
export const moveIntent = (id, window) => ({
  kind: 'move',
  targetWorkoutId: id,
  day: isoDay(window.start),
  after: clock24(window.start),
  before: clock24(window.end),
});

/** A free stretch this long says nothing about a slot, and the hours of a day it is looked for in. */
const OPEN_STRETCH = 4 * HOUR;
const LOOKED_IN = [6, 22];

/**
 * The calendar's part in a suggestion (`Basis.freeTime`): the gap it sits in, when that is between two meetings or short.
 *
 * @param {{start: number, end: number}} slot - The suggestion.
 * @param {{start: number, end: number}[]} busy - The person's meetings.
 * @returns {{from: number, to: number, earlier: any, after: any} | null} The gap with the meetings around it.
 */
export function freeTime(slot, busy) {
  const [open, close] = LOOKED_IN.map((hour) => dayStart(slot.start) + hour * HOUR);
  if (slot.start < open || slot.end > close || busy.some((one) => one.start < slot.end && one.end > slot.start)) return null;
  const earlier = busy.filter((one) => one.end <= slot.start && one.end > open).sort((a, b) => b.end - a.end)[0];
  const after = busy.filter((one) => one.start >= slot.end && one.start < close).sort((a, b) => a.start - b.start)[0];
  const from = earlier?.end ?? open;
  const to = after?.start ?? close;
  return (earlier && after) || to - from < OPEN_STRETCH ? { from, to, earlier, after } : null;
}
