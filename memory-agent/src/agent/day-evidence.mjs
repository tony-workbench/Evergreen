// A day's evidence in the agent's state: what is recorded, what the model is shown, and how many days support a slot.
import { SUPPORT_WINDOW, EVIDENCE_KEPT, SHOWN_STATES, fail } from './schema.mjs';
import { factEvidence, outcomeEvidence, extraEvidence, addDays } from './evidence.mjs';
import { current } from './state.mjs';

/** @import { AgentState, CleanExtras, DailyEvidence, EvidenceItem, Fact, Neighbor, Outcome, Result, StoredExtra } from '../types.mjs' */

/**
 * Store the fact engine's facts of one completed day as that day's evidence, and drop evidence older than 35 days.
 * @param {AgentState} state
 * @param {string} day
 * @param {Fact[]} facts
 * @param {string[]} [off] store fact types that are stopped
 * @param {boolean} [trim]
 * @returns {void}
 */
export function recordFacts(state, day, facts, off = [], trim = true) {
  state.evidence[day] = factEvidence(facts, off);
  if (!trim) return;
  const oldest = addDays(day, -EVIDENCE_KEPT);
  for (const d of Object.keys(state.evidence)) if (d <= oldest) delete state.evidence[d];
  for (const id of Object.keys(state.outcomes)) if (state.outcomes[id].day <= oldest) delete state.outcomes[id];
}
/**
 * Store outcomes. `reported` is the day whose evidence shows the outcome itself: the day it was first passed in (or its own day, if later).
 * @param {AgentState} state
 * @param {Outcome[]} outcomes
 * @param {string} day
 * @returns {void}
 */
export function recordOutcomes(state, outcomes, day) {
  for (const o of outcomes)
    state.outcomes[o.sessionId] = { ...o, reported: state.outcomes[o.sessionId]?.reported ?? (o.day > day ? o.day : day) };
}

/**
 * Store what the app knows about gear and the goal. A list that is given replaces that kind; an unchanged item keeps the day it was first told.
 * @param {AgentState} state
 * @param {CleanExtras} extras
 * @param {string} day
 * @returns {void}
 */
export function recordExtras(state, extras, day) {
  for (const kind of ['gear', 'goal']) {
    if (extras[kind] === undefined) continue;
    const next = {};
    for (const { id, ...rest } of extras[kind]) {
      const old = state.extras[id];
      const same = old && JSON.stringify({ ...old, day: 0 }) === JSON.stringify({ ...rest, day: 0 });
      next[id] = same ? old : { ...rest, day };
    }
    for (const id of Object.keys(state.extras)) if (id.startsWith(`${kind}.`)) delete state.extras[id];
    Object.assign(state.extras, next);
  }
}

/**
 * All evidence of a day (the engine's facts, the outcomes, gear and the goal), or null when the day was never rolled.
 * @param {AgentState} state
 * @param {string} day
 * @returns {EvidenceItem[] | null}
 */
export function dayEvidence(state, day) {
  if (!Object.hasOwn(state.evidence, day)) return null;
  return [...state.evidence[day], ...outcomeEvidence(state.outcomes, day), ...extraEvidence(state.extras, day)];
}
/**
 * What says whether a day's evidence was already applied.
 * @param {EvidenceItem[]} items
 * @param {(text: string) => string} sha256
 * @returns {string}
 */
export const hashOf = (items, sha256) => sha256(JSON.stringify(items));
/**
 * What the model is shown: a stopped slot is left out, and so is an item that supports nothing else.
 * @param {AgentState} state
 * @param {EvidenceItem[]} items
 * @returns {EvidenceItem[]}
 */
export const shown = (state, items) =>
  items.map((i) => ({ ...i, slots: i.slots.filter((s) => !state.stopped[s.slot]) })).filter((i) => i.slots.length > 0);

/**
 * On how many of the last 28 days the evidence supported this slot. A 28-day count of outcomes repeats daily, so only the outcomes themselves count.
 * @param {AgentState} state
 * @param {string} slot
 * @param {string} day
 * @returns {number}
 */
export function supportDays(state, slot, day) {
  let n = 0;
  for (let k = 0; k < SUPPORT_WINDOW; k++) {
    if ((dayEvidence(state, addDays(day, -k)) ?? []).some((i) => !i.id.startsWith('outcomes.') && i.slots.some((s) => s.slot === slot)))
      n += 1;
  }
  return n;
}

/**
 * Existing memories in the slots this evidence can touch, by exact slot key.
 * @param {AgentState} state
 * @param {EvidenceItem[]} items
 * @returns {Neighbor[]}
 */
export function neighborsFor(state, items) {
  const slots = new Set(items.flatMap((i) => i.slots.map((s) => s.slot)));
  return state.memories
    .filter((m) => slots.has(m.slot) && SHOWN_STATES.includes(m.state))
    .map((m) => ({
      memoryId: m.id,
      slot: m.slot,
      statement: current(m).statement,
      state: m.state,
      version: current(m).n,
      updated: m.updated,
    }));
}

/**
 * What the request needs for one day.
 * @param {AgentState} state
 * @param {string} day
 * @param {(text: string) => string} sha256
 * @returns {Result<DailyEvidence>}
 */
export function dailyEvidence(state, day, sha256) {
  if (state.off) return fail('memory_off');
  const all = dayEvidence(state, day);
  if (all === null) return fail('no_evidence');
  const items = shown(state, all);
  return {
    ok: true,
    day,
    alreadyDone: state.processed[day] === hashOf(all, sha256),
    evidence: items.map((i) => ({
      id: i.id,
      text: i.text,
      numbers: i.numbers,
      window: i.window,
      slots: i.slots.map((s) => s.slot),
      supportDays: Math.max(...i.slots.map((s) => supportDays(state, s.slot, day))),
    })),
    neighbors: neighborsFor(state, items),
  };
}
