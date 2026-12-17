// What the person can use and has done, and what that lets them do next.
//
// How a movement moves on (plan 4.2: more reps, then slower, then heavier, then the harder movement). A session "counts"
// when every set reached the top of the movement's range and the person didn't press "Too hard" on it: a history entry
// of such a session carries `tooHard: true` and never counts, whatever its numbers.
//   1. More reps: an item shows the movement's whole range, and the person climbs it.
//   2. Slower: after two sessions in a row that count, the next session carries `slow: true`: every rep's lowering phase
//      takes SLOW_EXTRA_SECONDS (2) seconds longer than the library's tempo. It stays until two slow sessions in a row
//      count; the history entry of a session done slow carries `slow: true`. A movement held for seconds skips it.
//   3. Heavier: once the slow step is behind it, a backpack movement gets LOAD_STEP_KG (1 kg) more after each session
//      that counts, up to LOAD_MAX_KG (12 kg). One session is enough for a kilogram (plan 5.C, the backpack).
//   4. Harder: the next movement up unlocks once the one before it has two sessions in a row that count (plan 5.C.1),
//      with its slow step behind it and, for a backpack movement, at least one heavier step taken. It never waits for
//      12 kg in the backpack.
// A movement the person left out or can't do is never a way up: the movement above it waits for the person's own "I can".
import { InputError } from '../pytime.mjs';
import { ALWAYS_THERE } from '../rules.mjs';
import { movementOf, MOVEMENTS } from './library.mjs';

/** @import { DoneMovement, DoneMovementInput, Movement, Person, Rules } from '../types.mjs' */

export const LOAD_MAX_KG = 12; // what a backpack holds safely
const IN_A_ROW = 2; // sessions in a row that count earn the next step

/**
 * @param {DoneMovementInput[] | null} [raw]
 * @returns {DoneMovement[]} oldest first
 */
export function readHistory(raw) {
  if (raw === undefined || raw === null) return [];
  if (!Array.isArray(raw)) throw new InputError('bad_content');
  return raw.map(readEntry).sort((a, b) => (a.day < b.day ? -1 : a.day > b.day ? 1 : 0));
}

// One history entry: `slow` and `tooHard` are true only when the phone wrote true, as WorkoutLog.engineHistory does.
function readEntry(h) {
  if (!h || typeof h.movementId !== 'string' || !Array.isArray(h.sets) || !h.sets.every((n) => Number.isFinite(n) && n >= 0))
    throw new InputError('bad_content');
  return {
    movementId: h.movementId,
    day: String(h.day ?? ''),
    sets: h.sets,
    load: Number.isFinite(h.load) ? h.load : null,
    slow: h.slow === true,
    tooHard: h.tooHard === true,
  };
}

const owns = (rules, m) => m.equipment.every((e) => rules.equipment.includes(e) || ALWAYS_THERE.includes(e));
const top = (m) => (m.dose.reps ?? m.dose.seconds)[1];
const timesOf = (history, id) => history.filter((h) => h.movementId === id);
const atTop = (m, t) => t.sets.length >= m.dose.sets && t.sets.every((n) => n >= top(m));
/**
 * A session that counts toward the next step: every set at the top, and "Too hard" not pressed.
 * @param {Movement} m
 * @param {DoneMovement} t
 * @returns {boolean}
 */
export const counts = (m, t) => !t.tooHard && atTop(m, t);
const lastTwoCount = (m, times) => times.length >= IN_A_ROW && times.slice(-IN_A_ROW).every((t) => counts(m, t));
/**
 * @param {DoneMovement[]} history
 * @param {Movement} m
 * @returns {boolean}
 */
export const countedLastTime = (history, m) => {
  const last = timesOf(history, m.id).at(-1);
  return Boolean(last) && counts(m, last);
};

/**
 * The last two sessions of this movement both count: every set at the top, "Too hard" not pressed.
 * @param {DoneMovementInput[]} history
 * @param {string} id
 * @returns {boolean}
 */
export function mastered(history, id) {
  return lastTwoCount(movementOf(id), timesOf(history, id));
}

// Where in a movement's own sessions the slow step was finished (the second of two slow sessions in a row that count), or -1.
function slowDoneAt(times, m) {
  for (let k = 1; k < times.length; k += 1)
    if (times[k - 1].slow && times[k].slow && counts(m, times[k - 1]) && counts(m, times[k])) return k;
  return -1;
}

/**
 * The slow step is behind this movement: it has no tempo to slow, or two slow sessions in a row counted.
 * @param {DoneMovement[]} history
 * @param {Movement} m
 * @returns {boolean}
 */
export const slowStepDone = (history, m) => !m.tempo || slowDoneAt(timesOf(history, m.id), m) >= 0;

/**
 * The next session of this movement is the slow step: two sessions in a row counted, or it is slow already and not done.
 * @param {DoneMovement[]} history
 * @param {Movement} m
 * @returns {boolean}
 */
export function nextIsSlow(history, m) {
  if (slowStepDone(history, m)) return false;
  const times = timesOf(history, m.id);
  return times.some((t) => t.slow) || lastTwoCount(m, times);
}

// The heavier step is behind a backpack movement: a session after the slow step carried more than the slow step did, or the
// slow step was already at what a backpack holds. A movement with no backpack has no heavier step.
function heavierStepDone(history, m) {
  if (!m.equipment.includes('backpack')) return true;
  const times = timesOf(history, m.id);
  const k = m.tempo ? slowDoneAt(times, m) : 0;
  if (k < 0 || !times.length) return false;
  const base = times[k].load ?? m.load ?? 0;
  return base >= LOAD_MAX_KG || times.slice(k + 1).some((t) => t.load !== null && t.load > base);
}

const doneBefore = (history, id) => history.some((h) => h.movementId === id);

/**
 * Why a movement can't be planned, or null. In order: not in the library, equipment the person doesn't have, on their avoid
 * list, marked "can't do", or not earned yet (its easier one isn't passed and the person hasn't said they can do it).
 * @param {Rules} rules
 * @param {DoneMovement[]} history
 * @param {string} id
 * @returns {string | null}
 */
export function blockOf(rules, history, id) {
  const m = movementOf(id);
  if (!m) return 'unknown_movement';
  if (!owns(rules, m)) return 'equipment_not_owned';
  if (rules.avoid.includes(id)) return 'avoided_movement';
  if (rules.movements[id] === 'cannot') return 'cannot_do';
  if (!earned(rules, history, m)) return 'gated_movement';
  return null;
}

// A chain's first usable movement needs nothing; later ones need the one before passed, or the person's "I can". When the
// one before needs equipment the person lacks, this one starts the chain, unless the library marks it `gated` (it needs
// balance, or is one many people can't do): a gated movement comes only after its easier one was really passed. When the
// one before is left out or marked "can't do", nothing above it is earned through it: its easier one stays in its place.
function earned(rules, history, m) {
  if (m.entry || rules.movements[m.id] === 'can' || doneBefore(history, m.id)) return true;
  const before = m.easier && movementOf(m.easier);
  if (!before) return true;
  if (excluded(rules, before)) return false;
  if (!owns(rules, before)) return !m.gated && earned(rules, history, before);
  return passed(history, before);
}

/**
 * @param {Rules} rules
 * @param {Movement} m
 * @returns {boolean} on the avoid list or marked "can't do"
 */
export const excluded = (rules, m) => rules.avoid.includes(m.id) || rules.movements[m.id] === 'cannot';

// Two sessions in a row that count, after the slow step and, with a backpack, after at least one heavier step.
const passed = (history, m) => mastered(history, m.id) && slowStepDone(history, m) && heavierStepDone(history, m);

/**
 * Can the person do any movement of this pattern now (owned, not avoided or "can't do", earned)?
 * @param {Rules} rules
 * @param {DoneMovement[]} history
 * @param {string} pattern
 * @returns {boolean}
 */
export const patternUsable = (rules, history, pattern) =>
  MOVEMENTS.some((m) => m.pattern === pattern && blockOf(rules, history, m.id) === null);

/**
 * Is it new to the person: not a chain's first, never done, not marked "can".
 * @param {Rules} rules
 * @param {DoneMovement[]} history
 * @param {Movement} m
 * @returns {boolean}
 */
export const isNew = (rules, history, m) =>
  !m.entry && !doneBefore(history, m.id) && rules.movements[m.id] !== 'can' && !(m.easier && !owns(rules, movementOf(m.easier)));

/**
 * The hardest movement in a chain the person can use now, or null. `person` is { rules, history } (a session request
 * serves); `allowNew` is false once the session has its one new movement.
 * @param {Person} person
 * @param {string} root
 * @param {boolean} allowNew
 * @returns {Movement | null}
 */
export function pickInChain(person, root, allowNew) {
  const { rules, history } = person;
  let pick = null;
  for (let m = movementOf(root); m; m = m.harder ? movementOf(m.harder) : null) {
    const block = blockOf(rules, history, m.id);
    if (block === 'equipment_not_owned') continue;
    if (block === 'gated_movement') break;
    // "Can't do" ends the chain: what comes after is harder. An avoided movement is only stepped over: the next one up
    // still needs its own "I can", or to have been done before (earned never passes through a movement left out).
    if (block === 'cannot_do') break;
    if (block) continue;
    if (isNew(rules, history, m) && !allowNew) break;
    pick = m;
    if (isNew(rules, history, m)) break;
  }
  return pick;
}
