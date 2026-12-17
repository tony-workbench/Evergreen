// One home session: a movement for each slot of its focus, dosed and fitted to the minutes.
import { MAIN_PATTERNS, movementOf, MOVEMENTS, chainOf } from './library.mjs';
import { LOAD_MAX_KG, countedLastTime, slowStepDone, nextIsSlow, readHistory, isNew, pickInChain } from './progress.mjs';
import { InputError } from '../pytime.mjs';
import { readRules } from '../rules.mjs';
import { FOCUS } from '../homeweek.mjs';

/** @import { ContentInput, ContentItem, Movement, SessionRequest, TimedItem, WorkoutContent } from '../types.mjs' */

export const MAX_NEW = 1; // at most one movement the person hasn't done yet, beyond each chain's first
export const SETUP_SECONDS = 30; // getting into place for each movement
export const LOAD_STEP_KG = 1; // one session that counts (after the slow step): one more litre of water
export const SLOW_EXTRA_SECONDS = 2; // the slow step: each rep's lowering phase takes this much longer
export const MIN_ITEMS = 4; // a session holds 4 to 5 movements (plan 4.2), fewer only when no 4 fit (see fitTime)
const REP_SECONDS = 3; // a rep of a movement with no tempo
const SECONDS_PER_MINUTE = 60;
const START_LOAD_KG = 2; // the backpack's start when the library names none
const REQUEST_MIN_MINUTES = 5; // a session request outside these minutes is not read
const REQUEST_MAX_MINUTES = 120;
const PAIN_EASE_AT = 4; // pain at this or more last time: one set fewer

// The chains a session of each focus works, in order. A core chain is picked by turns so the week varies.
const CORE = ['dead_bug', 'bird_dog', 'kneeling_side_plank'];
const SLOTS = {
  full: ['sit_to_stand', 'wall_push_up', 'backpack_row', 'hip_hinge', 'core'],
  lower: ['sit_to_stand', 'hip_hinge', 'wall_split_squat', 'glute_bridge', 'core'],
  upper: ['wall_push_up', 'backpack_row', 'backpack_press', 'prone_arm_raise', 'core'],
  full_lower: ['sit_to_stand', 'hip_hinge', 'wall_split_squat', 'wall_push_up', 'backpack_row'],
  full_upper: ['wall_push_up', 'backpack_row', 'backpack_press', 'sit_to_stand', 'core'],
};
// The patterns each focus works, for the movements a model may choose from.
export const FOCUS_PATTERNS = {
  full: [...MAIN_PATTERNS, 'core'],
  full_lower: [...MAIN_PATTERNS, 'core'],
  full_upper: [...MAIN_PATTERNS, 'core'],
  lower: ['lower_push', 'lower_pull', 'core'],
  upper: ['upper_push', 'upper_pull', 'core'],
};
// When a chain can't be used at all (no equipment for any of it, everything avoided), the next of these stands in.
const STAND_INS = {
  sit_to_stand: ['wall_split_squat', 'calf_raise'],
  hip_hinge: ['glute_bridge'],
  glute_bridge: ['hip_hinge'],
  wall_split_squat: ['sit_to_stand', 'calf_raise'],
  wall_push_up: ['backpack_press'],
  backpack_press: ['wall_push_up'],
  backpack_row: ['prone_arm_raise', 'backpack_curl'],
  prone_arm_raise: ['backpack_row', 'backpack_curl'],
};

const repSeconds = (m, slow) => (m.tempo ? m.tempo.down + m.tempo.hold + m.tempo.up + (slow ? SLOW_EXTRA_SECONDS : 0) : REP_SECONDS);

const topOf = (range) => range[1];

/**
 * Seconds one item takes at worst: every set at the top of its range on each side (plan 4.2 counts reps x seconds per rep
 * + rests, and the top is the longest a session can run), the rests between sets, and getting set up.
 * @param {TimedItem} item
 * @returns {number}
 */
export function itemSeconds(item) {
  const m = movementOf(item.movementId);
  const work = item.reps ? topOf(item.reps) * repSeconds(m, item.slow === true) : topOf(item.seconds);
  return item.sets * work * m.sides + Math.max(0, item.sets - 1) * item.rest + SETUP_SECONDS;
}

/**
 * @param {TimedItem[]} items
 * @returns {number}
 */
export const sessionMinutes = (items) => Math.ceil(items.reduce((sum, i) => sum + itemSeconds(i), 0) / SECONDS_PER_MINUTE);

function lastLoad(history, id) {
  const times = history.filter((h) => h.movementId === id && h.load !== null);
  return times.length ? times[times.length - 1].load : null;
}

const LOAD_MIN_KG = 1; // the lightest backpack load
const clampLoad = (kg) => Math.min(LOAD_MAX_KG, Math.max(LOAD_MIN_KG, kg));

// The backpack's kilograms: what the person set, else last time's, else the library's start. Last time counted (every set
// at the top, "Too hard" not pressed), with the slow step behind it: one more kilogram, up to what a backpack holds.
function loadFor(m, history, loads) {
  if (Number.isFinite(loads[m.id])) return clampLoad(loads[m.id]);
  const last = lastLoad(history, m.id);
  const up = last !== null && countedLastTime(history, m) && slowStepDone(history, m);
  return clampLoad((last ?? m.load ?? START_LOAD_KG) + (up ? LOAD_STEP_KG : 0));
}

// One movement dosed for the request's history and backpack loads, with `sets` sets.
function itemFor(req, m, sets) {
  const { history, loads } = req;
  const item = { movementId: m.id, sets, rest: m.rest, isNew: false };
  if (m.dose.reps) item.reps = [...m.dose.reps];
  else item.seconds = [...m.dose.seconds];
  if (m.equipment.includes('backpack')) item.load = loadFor(m, history, loads);
  if (nextIsSlow(history, m)) item.slow = true;
  return item;
}

/**
 * @param {ContentInput} a
 * @returns {SessionRequest}
 */
export function readSessionRequest(a) {
  if (!a || typeof a !== 'object') throw new InputError('bad_content');
  const rules = readRules(a.rules ?? {});
  const focus = a.focus ?? 'full';
  if (!FOCUS.includes(focus)) throw new InputError('bad_content');
  const minutes = Number.isInteger(a.minutes) ? a.minutes : rules.session.max;
  if (minutes < REQUEST_MIN_MINUTES || minutes > REQUEST_MAX_MINUTES) throw new InputError('bad_content');
  const loads = a.loads && typeof a.loads === 'object' && !Array.isArray(a.loads) ? a.loads : {};
  return {
    rules,
    focus,
    minutes,
    loads,
    history: readHistory(a.history),
    turn: Number.isInteger(a.turn) ? a.turn : 0,
    easeOff: Number.isFinite(a.lastPain) && a.lastPain >= PAIN_EASE_AT,
    deload: a.deload === true,
    sessionId: typeof a.sessionId === 'string' ? a.sessionId : null,
  };
}

// Pain at 4 or more last time, or a lighter week: one set fewer.
const EASE_SETS = 1; // easing off drops this many sets
/**
 * @param {SessionRequest} req
 * @param {Movement} m
 * @returns {number}
 */
export const sessionSets = (req, m) => (req.easeOff || req.deload ? Math.max(1, m.dose.sets - EASE_SETS) : m.dose.sets);
/**
 * @param {SessionRequest} req
 * @param {Movement} m
 * @returns {ContentItem}
 */
export const sessionItem = (req, m) => ({ ...itemFor(req, m, sessionSets(req, m)), isNew: isNew(req.rules, req.history, m) });

// The movement for one slot: its own chain, or the first stand-in chain not used yet. `taken` is the session so far:
// { used: the chains it uses, items: its items }.
function pickForSlot(req, slot, taken) {
  const { used } = taken;
  for (const root of [slot, ...(STAND_INS[slot] ?? [])]) {
    if (used.has(root)) continue;
    const pick = pickInChain(req, root, allowsNew(taken.items));
    if (pick) {
      used.add(root);
      return pick;
    }
  }
  return null;
}

/**
 * The items for one session, built by code: the focus's slots, then other chains up to MIN_ITEMS, fitted to the minutes.
 * @param {SessionRequest} req
 * @returns {ContentItem[]}
 */
export function buildSession(req) {
  const slots = SLOTS[req.focus].map((s) => (s === 'core' ? CORE[req.turn % CORE.length] : s));
  const items = [];
  const used = new Set();
  for (const slot of slots) {
    const pick = pickForSlot(req, slot, { used, items });
    if (!pick || items.some((i) => i.movementId === pick.id)) continue;
    items.push(sessionItem(req, pick));
  }
  fillToFewest(req, items, used);
  fitTime(items, req.minutes);
  return items;
}

const allowsNew = (items) => items.filter((i) => i.isNew).length < MAX_NEW;

// The chains of the focus's patterns, main patterns first (in the focus's order), then core.
const chainsFor = (focus) => [
  ...new Set(FOCUS_PATTERNS[focus].flatMap((p) => MOVEMENTS.filter((m) => m.pattern === p).map((m) => chainOf(m.id)))),
];

// Fewer than MIN_ITEMS after the slots (the equipment or the avoid list emptied some): any other chain of the focus's
// patterns the person can use goes in, so a session reaches four movements whenever the library allows it.
function fillToFewest(req, items, used) {
  for (const root of chainsFor(req.focus)) {
    if (items.length >= MIN_ITEMS) return;
    if (used.has(root)) continue;
    const pick = pickInChain(req, root, allowsNew(items));
    if (!pick) continue;
    used.add(root);
    items.push(sessionItem(req, pick));
  }
}

// Over the time: drop the last movement while more than MIN_ITEMS remain, then take sets off the longest. Only when every
// movement is down to one set and the session still runs over (a very short session: four movements of one set take about
// seven minutes) do movements below MIN_ITEMS go, the last first, so a session never runs past its minutes.
function fitTime(items, minutes) {
  dropOver(items, minutes, MIN_ITEMS);
  for (;;) {
    if (sessionMinutes(items) <= minutes) return;
    const longest = items.filter((i) => i.sets > 1).sort((a, b) => itemSeconds(b) - itemSeconds(a))[0];
    if (!longest) break;
    longest.sets -= 1;
  }
  dropOver(items, minutes, 1);
}

const dropOver = (items, minutes, fewest) => {
  while (sessionMinutes(items) > minutes && items.length > fewest) items.pop();
};

/**
 * @param {SessionRequest} req
 * @param {ContentItem[]} items
 * @returns {WorkoutContent}
 */
export const contentOf = (req, items) => ({ sessionId: req.sessionId, focus: req.focus, minutes: sessionMinutes(items), items });

/**
 * workoutContent({ sessionId, focus, minutes?, rules, history?, loads?, turn?, lastPain?, deload? })
 *   -> { content: { sessionId, focus, minutes, items: [{ movementId, sets, reps | seconds, load?, rest, isNew, slow? }] } }
 * @param {ContentInput} a
 * @returns {{ content: WorkoutContent }}
 */
export function workoutContent(a) {
  const req = readSessionRequest(a);
  return { content: contentOf(req, buildSession(req)) };
}

/**
 * Code's own session reaches MIN_ITEMS whenever the library, the equipment and the minutes allow (buildSession fills to it
 * and drops below it only when even one set of each doesn't fit), so this is honest: fewer than four is refused when four were possible.
 * @param {SessionRequest} req
 * @returns {number}
 */
export const fewestItems = (req) => Math.max(1, Math.min(MIN_ITEMS, buildSession(req).length));
