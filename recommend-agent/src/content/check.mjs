// Checks content anyone proposed against the library, the person's rules and what they have done.
import { MAX_SETS, MAX_ITEMS, WEEK_FLOOR_SETS, setsByPattern, WEEK_TARGET_SETS } from './week.mjs';
import { InputError } from '../pytime.mjs';
import { readRules } from '../rules.mjs';
import { readHistory, isNew, blockOf, excluded, patternUsable } from './progress.mjs';
import { sessionMinutes, readSessionRequest, fewestItems, MAX_NEW } from './session.mjs';
import { FOCUS } from '../homeweek.mjs';
import { MAIN_PATTERNS, movementOf, PATTERN_WORDS } from './library.mjs';

/** @import { AddContentViolation, CheckContentInput, ContentCheck, SessionRequest } from '../types.mjs' */

export const ID = /^[a-z0-9_]{1,48}$/;

/**
 * @param {number} sets
 * @returns {boolean}
 */
export const validSets = (sets) => Number.isInteger(sets) && sets >= 1 && sets <= MAX_SETS;

/**
 * checkContent({ content, rules, history?, minutes?, focus?, week?, floor? }) -> { pass, violations: [{ code, text, movementId? }] }
 * Codes: unknown_movement, bad_dose, equipment_not_owned, avoided_movement, gated_movement, too_many_new, session_too_long,
 * item_count (with `focus`: fewer than four movements when four were possible, or more than five), sets_below_floor and
 * sets_above_target (with `week`, a list of the week's contents: a main pattern with fewer than four sets, when the person
 * can do any movement of it, or more than ten).
 * @param {CheckContentInput} a
 * @returns {ContentCheck}
 */
export function checkContent(a) {
  if (!a || !a.content || !Array.isArray(a.content.items)) throw new InputError('bad_content');
  const rules = readRules(a.rules ?? {});
  const history = readHistory(a.history);
  const minutes = Number.isInteger(a.minutes) ? a.minutes : rules.session.max;
  const violations = [];
  const add = (code, text, movementId) => violations.push(movementId ? { code, text, movementId } : { code, text });
  const check = { rules, history, add };
  itemViolations(check, a.content.items);
  const length = sessionMinutes(timedItems(a.content.items));
  if (length > minutes) add('session_too_long', `The session takes about ${length} minutes; the person's sessions are at most ${minutes}.`);
  if (FOCUS.includes(a.focus)) countViolation(readSessionRequest({ ...a, minutes }), a.content.items.length, add);
  if (Array.isArray(a.week)) weekViolations(check, a.week, readFloor(a.floor));
  return { pass: violations.length === 0, violations };
}

/**
 * A session holds MIN_ITEMS to MAX_ITEMS movements; fewer only when code's own session for the same focus, rules, history
 * and minutes can't reach MIN_ITEMS (too little equipment, too many movements left out, or too few minutes).
 * @param {SessionRequest} req
 * @param {number} n
 * @param {AddContentViolation} add
 * @returns {void}
 */
export function countViolation(req, n, add) {
  const [lo, hi] = [fewestItems(req), MAX_ITEMS];
  if (n < lo || n > hi) add('item_count', `A session has ${lo} to ${hi} movements; this one has ${n}.`);
}

// `floor` ({ pattern: sets }) lowers a pattern's weekly floor below WEEK_FLOOR_SETS, never raises it: for a week whose own
// days can't reach four sets of a pattern, a model's week is held to what the rules' own week reaches.
function readFloor(raw) {
  const out = Object.fromEntries(MAIN_PATTERNS.map((p) => [p, WEEK_FLOOR_SETS]));
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return out;
  for (const p of MAIN_PATTERNS) if (Number.isInteger(raw[p]) && raw[p] >= 0) out[p] = Math.min(WEEK_FLOOR_SETS, raw[p]);
  return out;
}

// `check` is { rules, history, add }: the person's rules and history, and where a violation goes.
function itemViolations(check, items) {
  const { rules, history, add } = check;
  let fresh = 0;
  for (const item of items) {
    const id = item && typeof item.movementId === 'string' ? item.movementId : null;
    const m = movementOf(id);
    if (!m) {
      add(
        'unknown_movement',
        `${id && ID.test(id) ? id : 'A movement'} is not in the movement library.`,
        id && ID.test(id) ? id : undefined,
      );
      continue;
    }
    if (!validSets(item.sets)) add('bad_dose', `${m.name} needs between 1 and ${MAX_SETS} sets.`, m.id);
    if (item.slow !== undefined && typeof item.slow !== 'boolean') add('bad_dose', `${m.name} is either slow or not.`, m.id);
    blockViolation(check, m);
    if (isNew(rules, history, m)) fresh += 1;
  }
  if (fresh > MAX_NEW) add('too_many_new', `The session has ${fresh} movements the person hasn't done yet; at most ${MAX_NEW}.`);
}

function blockViolation({ rules, history, add }, m) {
  const block = blockOf(rules, history, m.id);
  const before = m.easier && movementOf(m.easier);
  if (block === 'equipment_not_owned') add(block, `${m.name} needs ${m.equipment.join(' and ')}, which the person doesn't have.`, m.id);
  else if (block === 'avoided_movement' || block === 'cannot_do')
    add('avoided_movement', `${m.name} is on the person's list to leave out.`, m.id);
  else if (block === 'gated_movement') add(block, gateText(rules, m, before), m.id);
}

function gateText(rules, m, before) {
  if (excluded(rules, before))
    return `${m.name} comes only with the person's own "I can": ${before.name}, the step before it, is left out.`;
  const heavier = before.equipment.includes('backpack') ? ' and one heavier backpack' : '';
  return `${m.name} comes only after ${before.name} has every set at the top of its range two sessions in a row, after its slower step${heavier}.`;
}

// The items that can be timed, with the library's rest and range where an item leaves them out.
function timedItems(items) {
  return items
    .filter((i) => movementOf(i?.movementId) && Number.isInteger(i.sets) && i.sets >= 1)
    .map((i) => {
      const m = movementOf(i.movementId);
      return { ...i, rest: Number.isFinite(i.rest) ? i.rest : m.rest, reps: i.reps ?? m.dose.reps, seconds: i.seconds ?? m.dose.seconds };
    });
}

// A pattern no movement of which fits the person's rules (equipment, avoid list, "can't do") can't be asked of the week.
// Above ten sets of a pattern is too many in any week (plan 4.2 step 5: 8 to 10).
function weekViolations({ rules, history, add }, week, floor) {
  const sets = setsByPattern(week.filter((c) => c && Array.isArray(c.items)));
  for (const p of MAIN_PATTERNS) {
    if (sets[p] < floor[p] && patternUsable(rules, history, p))
      add('sets_below_floor', `The week has ${sets[p]} sets of ${PATTERN_WORDS[p]}; at least ${floor[p]}.`);
    if (sets[p] > WEEK_TARGET_SETS[1])
      add('sets_above_target', `The week has ${sets[p]} sets of ${PATTERN_WORDS[p]}; at most ${WEEK_TARGET_SETS[1]}.`);
  }
}
