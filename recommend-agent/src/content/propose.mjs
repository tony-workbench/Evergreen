// What a model may choose from, and its proposal made into content.
import { isNew, pickInChain } from './progress.mjs';
import { sessionSets, FOCUS_PATTERNS, MAX_NEW, readSessionRequest, fewestItems, sessionItem, contentOf } from './session.mjs';
import { MOVEMENTS, chainOf, movementOf } from './library.mjs';
import { FOCUS_WORDS } from '../homeweek.mjs';
import { MAX_SETS, WEEK_FLOOR_SETS, WEEK_TARGET_SETS, MAX_ITEMS, setsByPattern } from './week.mjs';
import { ID, validSets, countViolation, checkContent } from './check.mjs';

/** @import { ContentCheck, ContentInput, ContentTarget, MovementChoice, ProposedContentInput, WorkoutContent } from '../types.mjs' */

export const MAX_PROPOSED_ITEMS = 8; // a proposal longer than this is not read past it
const RANGE_LENGTH = 2; // a range is [low, high]
const doseKey = (m) => (m.dose.reps ? 'reps' : 'seconds');

function choiceOf(req, m) {
  const fresh = isNew(req.rules, req.history, m);
  return {
    id: m.id,
    name: m.name,
    pattern: m.pattern,
    level: m.level,
    isNew: fresh,
    dose: { sets: sessionSets(req, m), [doseKey(m)]: [...m.dose[doseKey(m)]] },
  };
}

// Each chain of the focus's patterns: the hardest movement the person may do today and, when that one is new, the one below.
function choicesFor(req) {
  const roots = [...new Set(MOVEMENTS.filter((m) => FOCUS_PATTERNS[req.focus].includes(m.pattern)).map((m) => chainOf(m.id)))];
  const out = [];
  for (const root of roots) {
    const pick = pickInChain(req, root, true);
    if (!pick) continue;
    out.push(choiceOf(req, pick));
    const known = isNew(req.rules, req.history, pick) ? pickInChain(req, root, false) : null;
    if (known) out.push(choiceOf(req, known));
  }
  return out;
}

function briefLines(req, target) {
  const [lo, hi] = target.items;
  const lines = [
    `Choose ${lo} to ${hi} movements from the list for a ${FOCUS_WORDS[req.focus]} session, in the order to do them, and say why in one sentence.`,
    `The whole session, rests and getting set up included, takes at most ${target.minutes} minutes; code works out the time from the sets and reps.`,
    `At most ${MAX_NEW} of the movements may be one marked new.`,
    `Give each movement 1 to ${MAX_SETS} sets and, if you like, a range of reps or seconds inside its own; code sets the rest, the backpack's weight and the tempo.`,
    `Across the week every main pattern gets at least ${WEEK_FLOOR_SETS} sets, aiming for ${WEEK_TARGET_SETS[0]} to ${WEEK_TARGET_SETS[1]} and never more than ${WEEK_TARGET_SETS[1]}.`,
    'Answer with movement ids and numbers only: every word the person reads about a movement comes from the library.',
  ];
  if (req.deload || req.easeOff) lines.push('This session is lighter: the sets listed are already one fewer than usual.');
  return lines;
}

/**
 * contentBrief({ focus, rules, history?, loads?, minutes?, deload?, lastPain? }) -> { lines, choices, target }
 * The movements a model may choose from today (owned, not avoided, not "can't do", earned; a new one marked) and the
 * limits as plain sentences. No personal data and no calendar text.
 * @param {ContentInput} a
 * @returns {{ lines: string[], choices: MovementChoice[], target: ContentTarget }}
 */
export function contentBrief(a) {
  const req = readSessionRequest(a);
  const target = {
    minutes: req.minutes,
    items: [fewestItems(req), MAX_ITEMS],
    maxNew: MAX_NEW,
    sets: [1, MAX_SETS],
    weekSets: { floor: WEEK_FLOOR_SETS, aim: WEEK_TARGET_SETS },
  };
  return { lines: briefLines(req, target), choices: choicesFor(req), target };
}

// A proposed range of reps or seconds: a whole-number pair inside the library's range, or the library's range when left out.
function doseOf(m, raw) {
  const key = doseKey(m);
  if (raw[key === 'reps' ? 'seconds' : 'reps'] !== undefined) return null;
  const range = m.dose[key];
  const v = raw[key] === undefined ? range : raw[key];
  const ok =
    Array.isArray(v) && v.length === RANGE_LENGTH && v.every(Number.isInteger) && v[0] <= v[1] && v[0] >= range[0] && v[1] <= range[1];
  return ok ? { [key]: [...v] } : null;
}

const rangeWords = (m) => `${m.dose[doseKey(m)].join(' to ')} ${doseKey(m)}`;

// One proposed item as content, or null with a violation: unknown or repeated movement, sets or range out of bounds.
// `reading` is { taken: the ids read so far, add: where a violation goes }.
function proposedItem(req, raw, reading) {
  const { taken, add } = reading;
  const id = raw && typeof raw === 'object' && typeof raw.movementId === 'string' ? raw.movementId : null;
  const m = movementOf(id);
  if (!m) {
    add('unknown_movement', 'A proposed movement is not in the movement library.', id && ID.test(id) ? id : undefined);
    return null;
  }
  if (taken.has(m.id)) {
    add('duplicate_movement', `${m.name} is in the proposal twice.`, m.id);
    return null;
  }
  const dose = doseOf(m, raw);
  if (!validSets(raw.sets) || !dose) {
    add('bad_dose', `${m.name} needs 1 to ${MAX_SETS} sets and at most ${rangeWords(m)}.`, m.id);
    return null;
  }
  taken.add(m.id);
  return { ...sessionItem(req, m), sets: raw.sets, ...dose };
}

function readProposal(req, proposal, add) {
  const list = proposal && typeof proposal === 'object' && Array.isArray(proposal.items) ? proposal.items : null;
  if (!list) {
    add('bad_proposal', 'The proposal has no list of movements.');
    return [];
  }
  if (list.length > MAX_PROPOSED_ITEMS) {
    add('bad_proposal', `The proposal has ${list.length} movements; at most ${MAX_PROPOSED_ITEMS} are read.`);
    return [];
  }
  countViolation(req, list.length, add);
  const reading = { taken: new Set(), add };
  return list.map((raw) => proposedItem(req, raw, reading)).filter(Boolean);
}

// The week's contents with this session's in place of the one with the same id, or added.
const weekWith = (week, content) =>
  Array.isArray(week) ? [...week.filter((c) => !c || c.sessionId !== content.sessionId || content.sessionId === null), content] : undefined;

/**
 * proposedContent({ proposal: { items: [{ movementId, sets, reps?, seconds? }], reason? }, sessionId, focus, rules, history?,
 *   loads?, minutes?, week?, rulesWeek?, deload?, lastPain? }) -> { content, pass, violations: [{ code, text, movementId? }] }
 * `rulesWeek` is the week weekContent built for the same days: a pattern the rules' own week can't bring to four sets is
 * held to what it does reach, so a short week (one or two days at home) isn't refused for what no week of its days could do.
 * A model's proposal is untrusted: anything it gets wrong comes back as a violation, never a throw. Code fills rest, load,
 * isNew, slow and minutes as workoutContent would, then runs every checkContent check. `reason` never reaches the content.
 * Codes beyond checkContent's: bad_proposal, duplicate_movement; item_count counts the proposal's own list. Use `content`
 * only when `pass` is true.
 * @param {ProposedContentInput} a
 * @returns {ContentCheck & { content: WorkoutContent }}
 */
export function proposedContent(a) {
  const req = readSessionRequest(a);
  const violations = [];
  const add = (code, text, movementId) => violations.push(movementId ? { code, text, movementId } : { code, text });
  const content = contentOf(req, readProposal(req, a.proposal, add));
  const floor = Array.isArray(a.rulesWeek) ? setsByPattern(a.rulesWeek.filter((c) => c && Array.isArray(c.items))) : undefined;
  const checked = checkContent({
    content,
    rules: a.rules ?? {},
    history: a.history,
    minutes: req.minutes,
    week: weekWith(a.week, content),
    floor,
  });
  const all = [...violations, ...checked.violations];
  return { content, pass: all.length === 0, violations: all };
}
