// Forgetting: real deletion, never a state.
import { statementFor } from './statements.mjs';
import { allowedNumbers, numbersNotIn, addDays } from './evidence.mjs';
import { current, freshState, removeMemories } from './state.mjs';
import { dayEvidence } from './day-evidence.mjs';

/** @import { AgentState } from '../types.mjs' */

const FORGET_REACH = 34; // an aggregate computed up to this many days after a day may contain that day

/**
 * Forget one day when the app gave no snapshot, so nothing can be recomputed. Deleted: that day's evidence and outcomes; every
 * aggregate computed on that day or within 34 days after it (it may contain the day); every memory version left with no
 * evidence; every memory left with no version, with its events. The app rolls the day again afterwards, which gives new
 * evidence without the forgotten day.
 * @param {AgentState} state
 * @param {string} day
 * @returns {boolean}
 */
export function forgetDay(state, day) {
  const last = addDays(day, FORGET_REACH);
  delete state.evidence[day];
  delete state.processed[day];
  for (const d of Object.keys(state.evidence)) if (d > day && d <= last) state.evidence[d] = [];
  for (const id of Object.keys(state.outcomes)) if (state.outcomes[id].day === day) delete state.outcomes[id];
  const live = new Set(Object.keys(state.outcomes).map((id) => `outcome.${id.replace(/[^A-Za-z0-9_-]/g, '_')}`));
  const gone = new Set();
  for (const m of state.memories) {
    for (const v of m.versions) {
      v.evidence = v.evidence
        .map((r) => (r.day < day || r.day > last ? r : { day: r.day, ids: r.day === day ? [] : r.ids.filter((id) => live.has(id)) }))
        .filter((r) => r.ids.length > 0);
    }
    m.versions = m.versions.filter((v) => v.evidence.length > 0);
    if (m.versions.length === 0) gone.add(m.id);
    else m.updated = current(m).evidence.reduce((a, r) => (r.day > a ? r.day : a), '');
  }
  removeMemories(state, gone);
  return true;
}

/**
 * Forget one day when the app gave the snapshot: `days` are the later evidence days the caller has just recomputed without
 * the forgotten day. That day's evidence and outcomes are deleted. A memory keeps every version that still has evidence;
 * when the recomputed evidence no longer carries its numbers, the stale version is replaced by one written by code from
 * the evidence (a short sentence per kind, statements.mjs, and the fact's data). A memory whose slot the latest evidence no longer supports is deleted.
 * @param {AgentState} state
 * @param {string} day
 * @param {string[]} days
 * @returns {boolean}
 */
export function forgetDayRecomputed(state, day, days) {
  delete state.evidence[day];
  delete state.processed[day];
  for (const d of days) delete state.processed[d];
  for (const id of Object.keys(state.outcomes)) if (state.outcomes[id].day === day) delete state.outcomes[id];
  const affected = new Set(days);
  const last = days.length > 0 ? days[days.length - 1] : null;
  const gone = new Set();
  for (const m of state.memories) {
    const supporting = (d, ids) =>
      (dayEvidence(state, d) ?? []).filter((i) => ids.includes(i.id) && i.slots.some((s) => s.slot === m.slot));
    const hadLast = current(m).evidence.some((r) => r.day === last);
    let touched = false;
    for (const v of m.versions) {
      v.evidence = v.evidence
        .filter((r) => r.day !== day)
        .map((r) => {
          if (!affected.has(r.day)) return r;
          touched = true;
          return { day: r.day, ids: supporting(r.day, r.ids).map((i) => i.id) };
        })
        .filter((r) => r.ids.length > 0);
    }
    m.versions = m.versions.filter((v) => v.evidence.length > 0);
    if (m.versions.length === 0 || (hadLast && !current(m).evidence.some((r) => r.day === last))) {
      gone.add(m.id);
      continue;
    }
    const v = current(m);
    const ref = v.evidence.reduce((a, r) => (r.day > a.day ? r : a));
    if (touched && affected.has(ref.day)) {
      const items = supporting(ref.day, ref.ids);
      const item = items.find((i) => i.window !== 'day') ?? items[0];
      const data = item.slots.find((s) => s.slot === m.slot).data;
      if (numbersNotIn(v.statement, allowedNumbers(items)).length > 0 || JSON.stringify(data) !== JSON.stringify(v.data)) {
        m.versions[m.versions.length - 1] = {
          n: v.n + 1,
          statement: statementFor(item) ?? item.text,
          data,
          confidence: v.confidence,
          day: ref.day,
          evidence: [{ day: ref.day, ids: [item.id] }],
        };
      }
    }
    m.updated = current(m).evidence.reduce((a, r) => (r.day > a ? r.day : a), '');
  }
  removeMemories(state, gone);
  return true;
}

/**
 * Forget every memory and all evidence of the slots chosen by `match` (a stopped fact type): deleted, not rejected.
 * @param {AgentState} state
 * @param {(slot: string) => boolean} match
 * @returns {boolean}
 */
export function forgetSlots(state, match) {
  for (const d of Object.keys(state.evidence)) state.evidence[d] = state.evidence[d].filter((i) => !i.slots.every((s) => match(s.slot)));
  removeMemories(state, new Set(state.memories.filter((m) => match(m.slot)).map((m) => m.id)));
  return true;
}

/**
 * Forget everything computed: evidence, outcomes, memories, questions and the log. Only the stopped slot keys remain.
 * @param {AgentState} state
 * @returns {boolean}
 */
export function wipe(state) {
  Object.assign(state, {
    ...freshState(state.user),
    seq: state.seq,
    off: state.off,
    stopped: Object.fromEntries(Object.keys(state.stopped).map((k) => [k, { day: state.stopped[k].day, memoryId: null }])),
  });
  return true;
}
