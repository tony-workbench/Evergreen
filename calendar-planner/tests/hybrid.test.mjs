// The last check: whichever solver made it, a plan that breaks a hard rule never reaches the person.
import test from 'node:test';
import assert from 'node:assert/strict';
import { violations } from '../src/planner/check.mjs';
import { replanWith } from '../src/planner/engine.mjs';
import rules from '../src/planner/approaches/rules.mjs';
import search from '../src/planner/approaches/search.mjs';
import { plan, replan, day, WEEK } from './helpers.mjs';

// Two workouts that belong together, and no free time in the next weeks but the hours they are in and one hour after the run.
const FULL = {
  events: [
    { id: 'today-1', title: 'Busy', start: day(0, '05'), end: day(0, '18'), fixed: true },
    { id: 'today-2', title: 'Busy', start: day(0, '20'), end: day(0, '23', '45'), fixed: true },
    { id: 'next-1', title: 'Busy', start: day(1, '05'), end: day(1, '18'), fixed: true },
    { id: 'next-2', title: 'Busy', start: day(1, '19'), end: day(1, '23', '45'), fixed: true },
    ...Array.from({ length: 40 }, (_, n) => {
      const at = (time) => `${new Date(Date.parse('2026-11-11') + n * 864e5).toISOString().slice(0, 10)}T${time}:00-08:00`;
      return { id: `full-${n}`, title: 'Busy', start: at('05:00'), end: at('23:45'), fixed: true };
    }),
  ],
  workouts: [
    { id: 'a', activity: 'Running', title: 'Run', group: 'g', start: day(0, '18'), end: day(0, '19'), minutes: 60 },
    { id: 'b', activity: 'Yoga', title: 'Yoga', group: 'g', start: day(1, '18'), end: day(1, '19'), minutes: 60 },
  ],
};
const EMPTY = { ok: true, kind: 'none', message: '', proposed: [], undoToken: 'u-0', state: {} };

test('when the search breaks a rule as well, the answer is an error and nothing is proposed', () => {
  // The run moves an hour later; "yes, move both" leaves the yoga no free hour at all.
  const asked = replan(EMPTY, { type: 'drag', id: 'a', start: day(0, '19') }, FULL);
  assert.deepEqual([asked.kind, asked.state.pending.items], ['question', ['b']]);
  const change = { type: 'answer', answerId: 'all' };
  for (const solver of [rules, search]) {
    const { check } = replanWith({ ...WEEK, ...FULL, plan: asked, change }, solver);
    assert.deepEqual(
      violations(check.blocks, check).map((v) => [v.code, v.block]),
      [['overlap-event', 'b']],
      solver.name,
    );
  }
  const r = replan(asked, change, FULL);
  assert.deepEqual([r.ok, r.error.code, r.proposed], [false, 'NoValidPlan', undefined]);
  assert.match(r.error.text, /Nothing was changed\.$/);
  assert.equal(replan(asked, { type: 'answer', answerId: 'none' }, FULL).ok, true);
});

test('a plan that keeps every rule says which solver made it', () => {
  assert.equal(plan('find me a run').state.used, 'rules');
});

test('the check finds a workout on a day that was ruled out', () => {
  const block = { id: 'x', title: 'Run', activity: 'run', start: '2026-11-13T18:00:00.000Z', end: '2026-11-13T19:00:00.000Z' };
  const days = [Date.parse('2026-11-13')];
  assert.deepEqual(violations([block], { notDays: { id: 'x', days } }), [{ code: 'ruled-out-day', block: 'x' }]);
  assert.deepEqual(violations([block], { notDays: { id: 'y', days } }), []);
});
