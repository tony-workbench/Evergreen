// What the person can do with a memory: answer a question, confirm, stop and restore. Only the person makes these moves.
import {
  CANDIDATE,
  SAVED,
  CONFIRMED,
  REJECTED,
  SUPERSEDED,
  INACTIVE,
  OPEN,
  mayMove,
  GROUPS,
  SLOT_RE,
  groupOf,
  CODE_TEXT,
  fail,
} from './schema.mjs';
import { current, inSlot, usableIn, candidateIn, byId, move, closeReviews } from './state.mjs';

/** @import { AgentState, Changed, Memory, MemoryChoice, Moment, Result, ReviewRow } from '../types.mjs' */

const isObj = (x) => x !== null && typeof x === 'object' && !Array.isArray(x);
const REASON_TEXT = { model_unsure: 'The model was not sure.' };

/**
 * Open questions for the person ("Is this right?"): confirm with confirmMemory, say no with rejectMemory.
 * @param {AgentState} state
 * @returns {ReviewRow[]}
 */
export function reviewQueue(state) {
  return state.reviews.map((r) => {
    const m = byId(state, r.memoryId);
    const target = r.targetMemoryId ? byId(state, r.targetMemoryId) : null;
    return {
      reviewId: r.id,
      memoryId: m.id,
      key: m.slot,
      slot: m.slot,
      group: groupOf(m.slot),
      kind: m.kind,
      statement: current(m).statement,
      data: current(m).data,
      question: 'Is this right?',
      reason: { code: r.reason, text: CODE_TEXT[r.reason] ?? REASON_TEXT[r.reason] },
      day: r.day,
      targetMemoryId: target ? target.id : null,
      targetStatement: target ? current(target).statement : null,
    };
  });
}

// The memory meant: undefined when the choice is malformed, null when there is no such memory.
/** @param {AgentState} state @param {MemoryChoice} a @returns {Memory | null | undefined} */
const find = (state, a) => {
  if (!isObj(a)) return undefined;
  if (typeof a.memoryId === 'string') return byId(state, a.memoryId);
  if (typeof a.key === 'string' && SLOT_RE.test(a.key) && GROUPS.includes(groupOf(a.key)))
    return usableIn(state, a.key) ?? candidateIn(state, a.key);
  return undefined;
};
/** @param {Memory} m @returns {Result<Changed>} */
const done = (m) => ({ ok: true, memoryId: m.id, slot: m.slot, state: m.state });

/**
 * The person says a memory is right: candidate or saved becomes confirmed; a confirmed candidate replaces the memory it questioned.
 * @param {AgentState} state
 * @param {MemoryChoice} a
 * @param {Moment} ctx
 * @returns {Result<Changed>}
 */
export function confirmMemory(state, a, ctx) {
  const m = find(state, a);
  if (m === undefined) return fail('bad_arguments');
  if (m === null) return fail('not_found');
  if (m.state === CONFIRMED) return done(m);
  const old = m.state === CANDIDATE ? usableIn(state, m.slot) : null;
  if (!move(state, m, CONFIRMED, 'user', ctx, 'CONFIRM')) return fail('not_allowed');
  if (old) {
    move(state, old, SUPERSEDED, 'user', ctx, 'SUPERSEDE');
    old.supersededBy = m.id;
    m.supersedes = old.id;
    m.since = ctx.day;
  }
  closeReviews(state, m.id);
  return done(m);
}

/**
 * Stop slots: the memory in each becomes rejected and nothing is written to the slot until it is restored.
 * @param {AgentState} state
 * @param {string[]} slots
 * @param {Moment} ctx
 * @returns {boolean} whether there was a slot to change
 */
export function stopSlots(state, slots, ctx) {
  for (const slot of slots) {
    const kept = usableIn(state, slot) ?? candidateIn(state, slot);
    for (const m of inSlot(state, slot))
      if (OPEN.includes(m.state) && move(state, m, REJECTED, 'user', ctx, 'REJECT')) closeReviews(state, m.id);
    if (!state.stopped[slot]) state.stopped[slot] = { day: ctx.day, memoryId: kept ? kept.id : null };
  }
  return slots.length > 0;
}

/**
 * The person says "stop using this" ({ memoryId } or { key }): the memory becomes rejected and its slot is stopped.
 * Saying no to a question about a memory in use rejects only the proposed change; the same statement is not proposed again.
 * @param {AgentState} state
 * @param {MemoryChoice} a
 * @param {Moment} ctx
 * @returns {Result<Changed>}
 */
export function rejectMemory(state, a, ctx) {
  const m = find(state, a);
  if (m === undefined) return fail('bad_arguments');
  if (m === null) {
    if (typeof a.memoryId === 'string') return fail('not_found');
    stopSlots(state, [a.key], ctx); // a key with no memory yet: the slot is stopped all the same
    return { ok: true, memoryId: null, slot: a.key, state: REJECTED };
  }
  if (m.state === REJECTED) return done(m);
  if (!mayMove(m.state, REJECTED, 'user')) return fail('not_allowed');
  if ((m.state === CANDIDATE || m.state === INACTIVE) && usableIn(state, m.slot)) {
    move(state, m, REJECTED, 'user', ctx, 'REJECT'); // the memory in use stays, and so does its slot
    closeReviews(state, m.id);
    return done(m);
  }
  if (m.state === INACTIVE) move(state, m, REJECTED, 'user', ctx, 'REJECT');
  stopSlots(state, [m.slot], ctx);
  state.stopped[m.slot].memoryId = m.id;
  return done(m);
}

/**
 * Undo a stop ({ memoryId } or { key }): the slot can be written again and its rejected memory is saved (not confirmed).
 * @param {AgentState} state
 * @param {MemoryChoice} a
 * @param {Moment} ctx
 * @returns {Result<Changed>}
 */
export function restoreMemory(state, a, ctx) {
  if (!isObj(a)) return fail('bad_arguments');
  let m = typeof a.memoryId === 'string' ? byId(state, a.memoryId) : null;
  const slot = m ? m.slot : typeof a.key === 'string' ? a.key : null;
  if (slot === null) return fail(typeof a.memoryId === 'string' ? 'not_found' : 'bad_arguments');
  const stop = state.stopped[slot];
  if (!m && stop && stop.memoryId) m = byId(state, stop.memoryId);
  if (!stop && !(m && m.state === REJECTED)) return fail('not_found');
  if (m && m.state === REJECTED) {
    if (usableIn(state, slot)) return fail('slot_occupied');
    move(state, m, SAVED, 'user', ctx, 'RESTORE');
  }
  delete state.stopped[slot];
  return m ? done(m) : { ok: true, memoryId: null, slot, state: null };
}

/**
 * Undo the stops of these slots.
 * @param {AgentState} state
 * @param {string[]} slots
 * @param {Moment} ctx
 * @returns {boolean} whether there was a slot to change
 */
export function restoreSlots(state, slots, ctx) {
  let any = false;
  for (const slot of slots) if (state.stopped[slot] && restoreMemory(state, { key: slot }, ctx).ok) any = true;
  return any;
}
