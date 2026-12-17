// The life of one memory, checked over every state it can reach. Starting from an empty slot, each thing that can happen to
// it (a day's answer, the person's choices, forgetting, silence, an answer that arrives late) is tried in each state found,
// with the real functions of src/agent, until nothing new turns up. docs/MEMORY-STATES.md shows the same moves; a test compares them.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import {
  freshState,
  recordFacts,
  applyDaily,
  dayEvidence,
  confirmMemory,
  rejectMemory,
  restoreMemory,
  forgetDay,
  forgetSlots,
  wipe,
  memoryTable,
  EXPIRE_DAYS,
  STATES,
  USABLE,
} from '../src/agent/index.mjs';
import { sleepFact, SLEEP, USER, sha256 } from './helpers/agent-seed.mjs';

/** @import { AgentState, Memory, Proposal } from '../src/types.mjs' */
/**
 * What is tried in each state: the agent's file, today, and whether the person forgot this kind of fact.
 * @typedef {{ state: AgentState, day: string, forgotten: boolean }} World
 */
/** @typedef {{ name: string, actor: 'system' | 'user', run: (w: World) => void }} Step */

const SLOT = SLEEP.slot;
const FIRST_DAY = '2026-01-01';
const DAY_MS = 86400000;
const STRONG_DAYS_SEEN = 3; // from three days of support on, the checks treat a slot the same
const MOST_STATES = 5000; // far above what is found; more would mean the state keeps growing
// Two wordings of one fact, both true to the evidence, so a memory can be changed, asked about and refused.
const WORDINGS = [SLEEP.statement, 'Average sleep is 8.8 h a night over 7 days.'];

const later = (day, n) => new Date(Date.parse(`${day}T00:00:00Z`) + n * DAY_MS).toISOString().slice(0, 10);
const copy = (x) => JSON.parse(JSON.stringify(x));
const inUse = (s) => s.memories.find((m) => USABLE.includes(m.state)) ?? null;
const asked = (s) => s.memories.find((m) => m.state === 'candidate') ?? null;
const when = (w) => ({ day: w.day, at: `${w.day}T23:59:00Z` });
const wordingOf = (m) => m.versions[m.versions.length - 1].statement;
const answer = (w, proposals, day = w.day) => applyDaily(w.state, { day, proposals, at: when(w).at, sha256 });

// The next day is rolled as the app does it: a kind of fact the person forgot is left out.
function nextDay(w, days = 1) {
  w.day = later(w.day, days);
  recordFacts(w.state, w.day, w.forgotten ? [] : [sleepFact()]);
}
/** @param {Partial<Proposal>} change @param {(s: AgentState) => Memory | null} [target] @returns {Step['run']} */
const daily = (change, target) => (w) => {
  nextDay(w);
  const m = target?.(w.state);
  answer(w, [{ ...SLEEP, ...change, ...(m ? { targetMemoryId: m.id } : {}) }]);
};

/** @type {Step[]} */
const STEPS = [
  { name: 'a day with nothing proposed', actor: 'system', run: (w) => (nextDay(w), void answer(w, [])) },
  ...WORDINGS.flatMap((statement, i) => [
    { name: `ADD wording ${i}`, actor: /** @type {const} */ ('system'), run: daily({ op: 'ADD', statement }) },
    { name: `REVIEW wording ${i}`, actor: /** @type {const} */ ('system'), run: daily({ op: 'REVIEW', statement }) },
    ...[inUse, asked].flatMap((target) =>
      /** @type {const} */ (['NOOP', 'MERGE', 'SUPERSEDE']).map((op) => ({
        name: `${op} wording ${i} on the ${target === inUse ? 'memory in use' : 'open question'}`,
        actor: /** @type {const} */ ('system'),
        run: daily({ op, statement }, target),
      })),
    ),
  ]),
  { name: 'silence until it expires', actor: 'system', run: (w) => (nextDay(w, EXPIRE_DAYS + 1), void answer(w, [])) },
  { name: 'confirm the memory in use', actor: 'user', run: (w) => void confirmMemory(w.state, { memoryId: inUse(w.state)?.id }, when(w)) },
  { name: 'yes to the question', actor: 'user', run: (w) => void confirmMemory(w.state, { memoryId: asked(w.state)?.id }, when(w)) },
  { name: 'no to the question', actor: 'user', run: (w) => void rejectMemory(w.state, { memoryId: asked(w.state)?.id }, when(w)) },
  { name: 'stop', actor: 'user', run: (w) => void rejectMemory(w.state, { key: SLOT }, when(w)) },
  { name: 'restore', actor: 'user', run: (w) => void restoreMemory(w.state, { key: SLOT }, when(w)) },
  ...STATES.flatMap((from) =>
    /** @type {const} */ ([
      ['confirm', confirmMemory],
      ['reject', rejectMemory],
      ['restore', restoreMemory],
    ]).map(([name, call]) => ({
      name: `${name} a ${from} memory by its id`,
      actor: /** @type {const} */ ('user'),
      run: (/** @type {World} */ w) => void call(w.state, { memoryId: w.state.memories.find((m) => m.state === from)?.id }, when(w)),
    })),
  ),
  { name: 'forget the last day', actor: 'user', run: (w) => void forgetDay(w.state, w.day) },
  {
    name: 'forget this kind of fact',
    actor: 'user',
    run: (w) => {
      forgetSlots(w.state, (slot) => slot === SLOT);
      w.forgotten = true;
    },
  },
  {
    name: 'forget everything',
    actor: 'user',
    run: (w) => {
      wipe(w.state);
      w.state.off = true;
      w.forgotten = true;
    },
  },
  {
    name: 'allow it again',
    actor: 'user',
    run: (w) => {
      w.state.off = false;
      w.forgotten = false;
    },
  },
];
const FORGETS = ['forget this kind of fact', 'forget everything'];

/**
 * What tells two worlds apart: what the checks in src/agent read. Ids and dates are left out, and the memories that expired or
 * were replaced count once whatever they say, so the search ends.
 * @param {World} w
 */
function keyOf({ state, day, forgotten }) {
  const name = (id) => {
    const m = state.memories.find((x) => x.id === id);
    if (!m) return null;
    return ['inactive', 'superseded'].includes(m.state) ? m.state : `${m.state}:${WORDINGS.indexOf(wordingOf(m))}`;
  };
  const support = Object.keys(state.evidence).filter((d) => d > later(day, -EXPIRE_DAYS) && dayEvidence(state, d).length > 0).length;
  return JSON.stringify([
    [...new Set(state.memories.map((m) => name(m.id)))].sort(),
    state.reviews.map((r) => [name(r.memoryId), name(r.targetMemoryId)]),
    Object.values(state.stopped).map((s) => name(s.memoryId)),
    Object.hasOwn(state.processed, day),
    (dayEvidence(state, day) ?? []).length > 0,
    Math.min(support, STRONG_DAYS_SEEN),
    state.off,
    forgotten,
  ]);
}

/** Every world that can be reached, and every step taken between two of them. */
function explore() {
  /** @type {World} */
  const start = { state: freshState(USER), day: FIRST_DAY, forgotten: false };
  const seen = new Map([[keyOf(start), start]]);
  /** @type {{ step: Step, before: World, after: World }[]} */
  const taken = [];
  for (const before of seen.values()) {
    for (const step of STEPS) {
      const after = copy(before);
      step.run(after);
      taken.push({ step, before, after });
      const key = keyOf(after);
      if (!seen.has(key)) seen.set(key, after);
    }
    assert.ok(seen.size < MOST_STATES, 'the search does not end');
  }
  return { worlds: [...seen.values()], taken };
}
const { worlds, taken } = explore();

/** The moves of one step: [from, to, who], with `none` before a memory exists and `deleted` after it is gone. */
function movesOf({ step, before, after }) {
  const old = new Map(before.state.memories.map((m) => [m.id, m.state]));
  const now = new Map(after.state.memories.map((m) => [m.id, m.state]));
  return [...new Set([...old.keys(), ...now.keys()])]
    .map((id) => [old.get(id) ?? 'none', now.get(id) ?? 'deleted', step.actor])
    .filter(([from, to]) => from !== to);
}
const label = ({ step, before }) => `${step.name} from ${keyOf(before)}`;

test('every state of a memory is reached, and the search ends', () => {
  assert.deepEqual([...new Set(worlds.flatMap((w) => w.state.memories.map((m) => m.state)))].sort(), [...STATES].sort());
});

test('in every state: one memory in use and one question at most, and each open question has its candidate', () => {
  for (const w of worlds) {
    const by = (states) => w.state.memories.filter((m) => states.includes(m.state));
    assert.ok(by(USABLE).length <= 1 && by(['candidate']).length <= 1, keyOf(w));
    assert.deepEqual(
      w.state.reviews.map((r) => r.memoryId),
      by(['candidate']).map((m) => m.id),
      keyOf(w),
    );
  }
});

test('in every state: the table shows the memory in use and nothing else, and nothing from a stopped slot', () => {
  for (const w of worlds) {
    const rows = memoryTable(w.state, w.day).rows;
    const use = inUse(w.state);
    assert.ok(rows.length === 0 || (rows.length === 1 && rows[0].memoryId === use?.id && !w.state.off), keyOf(w));
    if (w.state.stopped[SLOT]) assert.deepEqual(rows, [], keyOf(w));
  }
});

test('only the person confirms, rejects, or brings a rejected memory back', () => {
  for (const t of taken)
    for (const [from, to, actor] of movesOf(t))
      if (to === 'confirmed' || to === 'rejected' || from === 'rejected') assert.equal(actor, 'user', label(t));
});

test('a stopped slot takes no answer: no day writes to it until the person restores it', () => {
  for (const t of taken)
    if (t.step.actor === 'system' && t.before.state.stopped[SLOT]) {
      assert.ok(t.after.state.stopped[SLOT], label(t));
      assert.ok(!movesOf(t).some(([from]) => from === 'none'), label(t));
    }
});

test('forgotten is deleted, and never comes back by itself', () => {
  for (const t of taken) {
    if (FORGETS.includes(t.step.name)) {
      const { memories, reviews, events, evidence } = t.after.state;
      assert.deepEqual([memories, reviews, events.filter((e) => e.memoryId), Object.values(evidence).flat()], [[], [], [], []], label(t));
    }
    if (t.before.forgotten) assert.deepEqual(t.after.state.memories, [], label(t));
  }
});

test('an answer that arrives after a forget writes nothing, for the day it was asked about or any other', () => {
  for (const t of taken) {
    if (!FORGETS.includes(t.step.name) && t.step.name !== 'forget the last day') continue;
    for (const statement of WORDINGS) {
      const w = copy(t.after);
      const had = copy(w.state.memories);
      answer(w, [{ ...SLEEP, statement }], t.before.day);
      assert.deepEqual(w.state.memories, had, label(t));
    }
  }
});

test('the same answer twice for one day changes nothing the second time', () => {
  for (const t of taken) {
    if (t.step.actor !== 'system' || t.after.state.off) continue;
    const again = copy(t.after);
    assert.equal(answer(again, [SLEEP]).alreadyDone, true, label(t));
    assert.deepEqual(again.state, t.after.state, label(t));
  }
});

test('docs/MEMORY-STATES.md lists exactly the moves that happen', () => {
  const doc = fs.readFileSync(new URL('../docs/MEMORY-STATES.md', import.meta.url), 'utf8');
  const listed = [...doc.matchAll(/^\| `(\w+)` \| `(\w+)` \| (code|the person)/gm)].map(
    ([, from, to, who]) => `${from} > ${to} by ${who === 'code' ? 'system' : 'user'}`,
  );
  const found = new Set(taken.flatMap(movesOf).map(([from, to, actor]) => `${from} > ${to} by ${actor}`));
  assert.deepEqual(listed.sort(), [...found].sort());
});
