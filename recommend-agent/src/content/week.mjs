// A week of sessions, with the sets of each main pattern brought to the floor and toward the target.
import { MAIN_PATTERNS, movementOf, PATTERN_WORDS, chainOf } from './library.mjs';
import { InputError } from '../pytime.mjs';
import { readSessionRequest, contentOf, buildSession, MIN_ITEMS, sessionMinutes, MAX_NEW, sessionItem } from './session.mjs';
import { patternUsable, pickInChain } from './progress.mjs';

/** @import { SessionSets, WeekContentInput, WorkoutContent } from '../types.mjs' */

export const WEEK_FLOOR_SETS = 4; // every main pattern gets at least this many sets in a week
export const WEEK_TARGET_SETS = [8, 10]; // and aims for this many
export const MAX_ITEMS = 5;
export const MAX_SETS = 6;
export const MAX_SETS_ADDED = 24; // a week adds at most this many sets while reaching for its floor and target
const UNCOUNTED_SETS = 99; // a pattern with no sets yet sorts as if it had plenty

/**
 * The sets each main pattern has in these sessions.
 * @param {SessionSets[]} contents
 * @returns {Record<string, number>}
 */
export const setsByPattern = (contents) => {
  const out = Object.fromEntries(MAIN_PATTERNS.map((p) => [p, 0]));
  for (const i of contents.flatMap((c) => c.items)) {
    const p = movementOf(i.movementId)?.pattern;
    if (p in out) out[p] += i.sets;
  }
  return out;
};

/**
 * weekContent({ sessions: [{ sessionId, focus }], rules, history?, loads?, deload? }) -> { contents, setsByPattern, target, note }
 * Each session as workoutContent builds it, then the week's sets per main pattern (plan 4.2 step 5): at least four, then
 * a set at a time toward eight while a session has the minutes for it, and never more than ten (a movement goes, or a set).
 * When the week can't reach eight, the note says how many sets it has.
 * @param {WeekContentInput} a
 * @returns {{ contents: WorkoutContent[], setsByPattern: Record<string, number>, target: number[], note: string | null }}
 */
export function weekContent(a) {
  if (!a || !Array.isArray(a.sessions)) throw new InputError('bad_content');
  const reqs = a.sessions.map((s, turn) => readSessionRequest({ ...a, ...s, turn }));
  const contents = reqs.map((r) => contentOf(r, buildSession(r)));
  fillPatterns(contents, reqs);
  const sets = setsByPattern(contents);
  return { contents, setsByPattern: sets, target: WEEK_TARGET_SETS, note: weekNote(contents, reqs, sets) };
}

// A main pattern no session has gets a movement; then sets go where a pattern is below the floor, come off any pattern
// above the target's top, and go toward the target (not in a lighter week, whose sessions are one set short on purpose).
function fillPatterns(contents, reqs) {
  const week = { contents, reqs };
  for (const pattern of MAIN_PATTERNS) if (contents.length > 1 && setsByPattern(contents)[pattern] === 0) addItem(week, pattern);
  for (const pattern of MAIN_PATTERNS) raiseToFloor(week, pattern);
  for (const pattern of MAIN_PATTERNS) capPattern(contents, pattern);
  if (!reqs.some((r) => r.deload)) raiseToTarget(week);
}

// Sets of `pattern` added (or swapped in) one at a time until it has the floor's four, or nothing more works.
function raiseToFloor(week, pattern) {
  for (let guard = 0; guard < MAX_SETS_ADDED && setsByPattern(week.contents)[pattern] < WEEK_FLOOR_SETS; guard += 1) {
    if (!addSet(week, pattern, true)) return;
  }
}

// One set at a time to the pattern furthest below eight that a session has the minutes for, until none has.
function raiseToTarget(week) {
  for (let guard = 0; guard < MAX_SETS_ADDED; guard += 1) {
    const sets = setsByPattern(week.contents);
    const short = MAIN_PATTERNS.filter((p) => sets[p] > 0 && sets[p] < WEEK_TARGET_SETS[0]).sort((x, y) => sets[x] - sets[y]);
    if (!short.some((p) => addSet(week, p, false))) return;
  }
}

// Above ten sets of a pattern: a movement of it goes from a session that keeps four movements, when the pattern keeps
// eight; otherwise a set comes off its movement with the most sets.
function capPattern(contents, pattern) {
  for (let guard = 0; guard < MAX_SETS_ADDED; guard += 1) {
    const over = setsByPattern(contents)[pattern] - WEEK_TARGET_SETS[1];
    if (over <= 0 || !(dropItemOf(contents, pattern, over) || dropSetOf(contents, pattern))) return;
  }
}

function dropItemOf(contents, pattern, over) {
  const room = over + WEEK_TARGET_SETS[1] - WEEK_TARGET_SETS[0];
  const spot = contents
    .filter((c) => c.items.length > MIN_ITEMS)
    .flatMap((c) => c.items.filter((i) => patternOf(i) === pattern && i.sets <= room).map((i) => ({ c, i })))
    .sort((x, y) => y.i.sets - x.i.sets)[0];
  if (!spot) return false;
  spot.c.items = spot.c.items.filter((i) => i !== spot.i);
  spot.c.minutes = sessionMinutes(spot.c.items);
  return true;
}

// The set comes off the movement with the most sets, in the longest session when two have as many, so the week stays even.
function dropSetOf(contents, pattern) {
  const spot = contents
    .flatMap((c) => c.items.filter((i) => patternOf(i) === pattern && i.sets > 1).map((i) => ({ c, i })))
    .sort((x, y) => y.i.sets - x.i.sets || y.c.minutes - x.c.minutes)[0];
  if (!spot) return false;
  spot.i.sets -= 1;
  spot.c.minutes = sessionMinutes(spot.c.items);
  return true;
}

function weekNote(contents, reqs, sets) {
  if (!contents.length) return null;
  const none = MAIN_PATTERNS.filter((p) => sets[p] === 0 && !patternUsable(reqs[0].rules, reqs[0].history, p));
  const short = MAIN_PATTERNS.filter((p) => sets[p] < WEEK_TARGET_SETS[0] && !none.includes(p));
  const notes = [];
  if (short.length)
    notes.push(
      `This week has ${short.map((p) => `${sets[p]} sets of ${PATTERN_WORDS[p]}`).join(', ')}, below the ${WEEK_TARGET_SETS[0]} to ${WEEK_TARGET_SETS[1]} aimed for.`,
    );
  if (none.length)
    notes.push(`No movement for ${none.map((p) => PATTERN_WORDS[p]).join(' or ')} fits your equipment and the movements you left out.`);
  return notes.length ? notes.join(' ') : null;
}

const patternOf = (item) => movementOf(item.movementId).pattern;
const withSets = (items, item, sets) => items.map((x) => (x === item ? { ...x, sets } : x));
const floorOf = (pattern) => (MAIN_PATTERNS.includes(pattern) ? WEEK_FLOOR_SETS : 0);

// One more set of `pattern` somewhere in the week: in the session with the most time left, or, with `swap` and when none
// has the time, in place of a set of the pattern furthest above the floor in the same session. Toward the target (no
// `swap`), a lighter session (pain last time) takes no extra set. `week` is { contents, reqs }. False when nothing works.
function addSet(week, pattern, swap) {
  const { contents, reqs } = week;
  const spots = contents
    .flatMap((c, k) => c.items.filter((i) => patternOf(i) === pattern && i.sets < MAX_SETS).map((i) => ({ c, k, i })))
    .filter(({ k }) => swap || !reqs[k].easeOff);
  const fits = spots
    .filter(({ c, k, i }) => sessionMinutes(withSets(c.items, i, i.sets + 1)) <= reqs[k].minutes)
    .sort((x, y) => x.c.minutes - y.c.minutes)[0];
  if (fits) {
    fits.i.sets += 1;
    fits.c.minutes = sessionMinutes(fits.c.items);
    return true;
  }
  return swap && spots.some((spot) => swapSet(week, spot));
}

// A set moves to `i` from another movement of the same session whose pattern stays at its floor, if the session still fits.
function swapSet({ contents, reqs }, { c, k, i }) {
  const sets = setsByPattern(contents);
  const donor = c.items
    .filter((d) => d !== i && d.sets > 1 && (sets[patternOf(d)] ?? 0) - 1 >= floorOf(patternOf(d)))
    .sort((a, b) => (sets[patternOf(b)] ?? UNCOUNTED_SETS) - (sets[patternOf(a)] ?? UNCOUNTED_SETS))[0];
  if (!donor) return false;
  const items = c.items.map((x) => (x === i ? { ...x, sets: x.sets + 1 } : x === donor ? { ...x, sets: x.sets - 1 } : x));
  if (sessionMinutes(items) > reqs[k].minutes) return false;
  i.sets += 1;
  donor.sets -= 1;
  c.minutes = sessionMinutes(c.items);
  return true;
}

// The chains that work each main pattern, in the order a week reaches for them when it has none of that pattern.
const PATTERN_ROOTS = {
  lower_push: ['sit_to_stand', 'wall_split_squat', 'calf_raise'],
  lower_pull: ['hip_hinge', 'glute_bridge'],
  upper_push: ['wall_push_up', 'backpack_press'],
  upper_pull: ['backpack_row', 'prone_arm_raise', 'backpack_curl'],
};

// A week whose sessions all lost the same pattern to the time limit (two short full-body sessions drop the hinge in both):
// put a movement of it into one session, after the others or in place of a movement of the pattern with the most sets,
// as long as that pattern keeps its floor and the session still fits. `week` is { contents, reqs }. False when nothing works.
function addItem(week, pattern) {
  const { contents, reqs } = week;
  const order = contents.map((c, k) => k).sort((x, y) => contents[x].minutes - contents[y].minutes);
  for (const k of order) {
    const item = itemOfPattern(contents[k], reqs[k], pattern);
    if (item && placeItem(week, k, item)) return true;
  }
  return false;
}

// A movement of `pattern` from a chain the session doesn't use yet, as code would dose it, or null.
function itemOfPattern(c, req, pattern) {
  const allowNew = c.items.filter((i) => i.isNew).length < MAX_NEW;
  const taken = new Set(c.items.map((i) => chainOf(i.movementId)));
  for (const root of PATTERN_ROOTS[pattern]) {
    if (taken.has(root)) continue;
    const pick = pickInChain(req, root, allowNew);
    if (pick) return sessionItem(req, pick);
  }
  return null;
}

// Session `k` of the week with `item` added, or swapped in for a movement whose pattern keeps its floor, trimmed of sets to fit.
function placeItem(week, k, item) {
  const { contents } = week;
  const [c, req] = [contents[k], week.reqs[k]];
  const counts = setsByPattern(contents);
  const swaps = c.items
    .filter((i) => counts[patternOf(i)] === undefined || counts[patternOf(i)] - i.sets >= WEEK_FLOOR_SETS)
    .sort((a, b) => (counts[patternOf(b)] ?? UNCOUNTED_SETS) - (counts[patternOf(a)] ?? UNCOUNTED_SETS));
  const tries = [[...c.items, item], ...swaps.map((out) => c.items.map((i) => (i === out ? item : i)))];
  for (const items of tries) {
    const fitted = trimToFit(items, item, req.minutes);
    if (!fitted) continue;
    c.items = fitted;
    c.minutes = sessionMinutes(fitted);
    return true;
  }
  return false;
}

// A copy of `items` with sets taken off the movements other than `keep` (never below one) until it fits, or null.
function trimToFit(items, keep, minutes) {
  if (items.length > MAX_ITEMS) return null;
  const fitted = items.map((i) => ({ ...i }));
  for (const i of fitted.filter((x) => x.movementId !== keep.movementId).sort((a, b) => b.sets - a.sets)) {
    while (i.sets > 1 && sessionMinutes(fitted) > minutes) i.sets -= 1;
  }
  return sessionMinutes(fitted) > minutes ? null : fitted;
}
