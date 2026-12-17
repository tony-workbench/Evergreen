// The memory agent's state and the small moves every other module makes on it. Pure: no file access, no clock.
import { CANDIDATE, SAVED, SUPERSEDED, USABLE, EVENTS_KEPT, mayMove } from './schema.mjs';

/** @import { AgentState, LogEntry, Memory, MemoryVersion, Moment, State } from '../types.mjs' */

/**
 * The state of a person with no memory yet.
 * @param {string} user
 * @returns {AgentState}
 */
export const freshState = (user) => ({
  v: 1,
  user,
  seq: 0,
  off: false,
  evidence: {},
  outcomes: {},
  extras: {},
  processed: {},
  memories: [],
  reviews: [],
  events: [],
  stopped: {},
});

/**
 * The version in use.
 * @param {Memory} m
 * @returns {MemoryVersion}
 */
export const current = (m) => m.versions[m.versions.length - 1];
/**
 * A statement as it is compared: case and spacing left out.
 * @param {string} s
 * @returns {string}
 */
export const norm = (s) => s.toLowerCase().replace(/\s+/g, ' ').trim();
/**
 * @param {AgentState} state
 * @param {string} slot
 * @returns {Memory[]}
 */
export const inSlot = (state, slot) => state.memories.filter((m) => m.slot === slot);
/**
 * The slot's memory in use, or null.
 * @param {AgentState} state
 * @param {string} slot
 * @returns {Memory | null}
 */
export const usableIn = (state, slot) => inSlot(state, slot).find((m) => USABLE.includes(m.state)) ?? null;
/**
 * The slot's open question, or null.
 * @param {AgentState} state
 * @param {string} slot
 * @returns {Memory | null}
 */
export const candidateIn = (state, slot) => inSlot(state, slot).find((m) => m.state === CANDIDATE) ?? null;
/**
 * @param {AgentState} state
 * @param {string} id
 * @returns {Memory | null}
 */
export const byId = (state, id) => state.memories.find((m) => m.id === id) ?? null;

/**
 * Adds one entry to the log, which keeps the latest 400.
 * @param {AgentState} state
 * @param {Omit<LogEntry, 'n'>} e
 * @returns {void}
 */
export function log(state, e) {
  state.events.push({ n: state.events.length === 0 ? 1 : state.events[state.events.length - 1].n + 1, ...e });
  if (state.events.length > EVENTS_KEPT) state.events.splice(0, state.events.length - EVENTS_KEPT);
}

/**
 * Moves a memory to another state when that actor may; false when not.
 * @param {AgentState} state
 * @param {Memory} m
 * @param {State} to
 * @param {'system' | 'user'} actor
 * @param {Moment} ctx
 * @param {string} op
 * @returns {boolean}
 */
export function move(state, m, to, actor, ctx, op) {
  if (!mayMove(m.state, to, actor)) return false;
  log(state, { day: ctx.day, at: ctx.at, actor, op, memoryId: m.id, slot: m.slot, from: m.state, to, version: current(m).n });
  m.state = to;
  return true;
}

/**
 * @param {AgentState} state
 * @param {string} memoryId
 * @returns {void}
 */
export const closeReviews = (state, memoryId) => {
  state.reviews = state.reviews.filter((r) => r.memoryId !== memoryId);
};

/**
 * Deletes memories with their questions and log entries, and mends what pointed to them.
 * @param {AgentState} state
 * @param {Set<string>} ids
 * @returns {void}
 */
export function removeMemories(state, ids) {
  state.memories = state.memories.filter((m) => !ids.has(m.id));
  state.reviews = state.reviews
    .filter((r) => !ids.has(r.memoryId))
    .map((r) => (ids.has(r.targetMemoryId) ? { ...r, targetMemoryId: null } : r));
  state.events = state.events.filter((e) => !ids.has(e.memoryId));
  for (const m of state.memories) {
    if (ids.has(m.supersedes)) m.supersedes = null;
    if (ids.has(m.supersededBy)) {
      m.supersededBy = null;
      if (m.state === SUPERSEDED && !usableIn(state, m.slot)) m.state = SAVED; // its successor is gone: the earlier memory stands again
    }
  }
  for (const s of Object.values(state.stopped)) if (ids.has(s.memoryId)) s.memoryId = null;
}
