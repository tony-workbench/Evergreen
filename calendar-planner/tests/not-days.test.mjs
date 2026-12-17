// Days a person rules out ("any day but Friday"): said or sent, an added or moved workout never lands on one.
import test from 'node:test';
import assert from 'node:assert/strict';
import { read } from '../src/planner/fitness.mjs';
import { plan, replan, day, date, get } from './helpers.mjs';

const ask = (intent, more = {}) => plan(undefined, { ...more, intent });
const FRIDAY = '2026-11-13';
// The whole week is full but Friday and the Friday after it.
const ONLY_FRIDAYS = {
  workouts: [],
  events: [0, 1, 2, 3, 5, 6, 7, 8, 9, 10].map((n) => ({
    id: `e${n}`,
    title: 'Busy',
    start: day(n, '05'),
    end: day(n, '23', '45'),
    fixed: true,
  })),
};
const NOW = Date.parse('2026-11-09T09:00:00.000Z');
const ruledOut = (text) => {
  const { notDays } = read(text, { nowMs: NOW, blocks: [], onDay: () => 'that day' });
  return notDays && [...new Set(notDays.map((t) => new Date(t).toISOString().slice(0, 10)))];
};

test('an added workout skips the days ruled out, whatever else is free', () => {
  assert.equal(date(ask({ kind: 'add', activity: 'run' }, ONLY_FRIDAYS).proposed[0].start), FRIDAY);
  const r = ask({ kind: 'add', activity: 'run', notDays: [FRIDAY] }, ONLY_FRIDAYS);
  assert.equal(date(r.proposed[0].start), '2026-11-20');
  const both = ask({ kind: 'add', activity: 'run', notDays: [FRIDAY, '2026-11-20'] }, ONLY_FRIDAYS);
  assert.equal(date(both.proposed[0].start), '2026-11-21');
});

test('a usual time on a day ruled out is not used', () => {
  const memory = { slots: [{ key: 'k', activity: 'run', weekday: 4, hour: 18, minutes: 45 }] };
  assert.equal(ask({ kind: 'add', activity: 'run' }, { memory }).proposed[0].start, day(4, '18'));
  assert.notEqual(date(ask({ kind: 'add', activity: 'run', notDays: [FRIDAY] }, { memory }).proposed[0].start), FRIDAY);
});

test('a day that is both asked for and ruled out loses, and the message says so', () => {
  for (const more of [{}, { after: '18:00' }, { after: '18:00', exact: true }, { partOfDay: 'morning' }]) {
    const r = ask({ kind: 'add', activity: 'run', day: FRIDAY, notDays: [FRIDAY], ...more });
    assert.equal(date(r.proposed[0].start), '2026-11-14', JSON.stringify(more));
    assert.match(r.message, /You ruled that day out, so I picked the next free time\./);
  }
  assert.equal(date(ask({ kind: 'add', activity: 'rest', day: FRIDAY, notDays: [FRIDAY] }).proposed[0].start), '2026-11-14');
});

test('a range of days keeps its other days', () => {
  const r = ask({ kind: 'add', activity: 'yoga', day: FRIDAY, dayTo: '2026-11-15', notDays: [FRIDAY, '2026-11-14'] });
  assert.equal(date(r.proposed[0].start), '2026-11-15');
  assert.doesNotMatch(r.message, /ruled/);
});

test('a moved workout never lands on a day ruled out', () => {
  const next = ask({ kind: 'move', targetWorkoutId: 'w2', notDays: ['2026-11-12'] });
  assert.equal(date(get(next, 'w2').start), FRIDAY);
  const skip = ask({ kind: 'move', targetWorkoutId: 'w2', notDays: ['2026-11-12', FRIDAY] });
  assert.equal(date(get(skip, 'w2').start), '2026-11-14');
  // Moved off its own day at a named time: the time still holds.
  const timed = ask({ kind: 'move', targetWorkoutId: 'w2', after: '17:00', exact: true, notDays: ['2026-11-12'] });
  assert.notEqual(date(get(timed, 'w2').start), '2026-11-12');
  assert.equal(get(timed, 'w2').start.slice(11, 16), '17:00');
});

test('what was ruled out still holds in a follow-up, until the person names a day or drags', () => {
  const first = plan('find me a run any day but friday', ONLY_FRIDAYS);
  assert.equal(date(first.proposed[0].start), '2026-11-21');
  const follow = (change, p = first) => replan(p, change, ONLY_FRIDAYS);
  const earlier = follow({ type: 'text', text: 'move it to this week' });
  assert.notEqual(date(get(earlier, 'new-1').start), FRIDAY);
  const named = follow({ type: 'text', text: 'move it to friday' });
  assert.equal(date(get(named, 'new-1').start), FRIDAY);
  const dragged = follow({ type: 'drag', id: 'new-1', start: day(4, '10') });
  assert.equal(dragged.proposed[0].start, day(4, '10'));
  assert.equal(dragged.state.notDays, undefined);
});

test('the rules reader takes "but", "not" and "except" with a day, and nothing else', () => {
  const fridays = ['2026-11-13', '2026-11-20', '2026-11-27', '2026-12-04', '2026-12-11'];
  for (const text of [
    'find me a run any day but friday',
    'find me a run any day except Friday',
    'yoga any day this week but Friday',
    'find me a run, not on friday',
    'a run some day other than friday',
    'find me a run but not Friday morning',
  ])
    assert.deepEqual(ruledOut(text), fridays, text);
  assert.deepEqual(ruledOut('find me a run, not tomorrow'), ['2026-11-10']);
  assert.deepEqual(ruledOut('find me a run, not next friday'), ['2026-11-20']);
  assert.equal(ruledOut('find me a run except friday or saturday').length, 10);
  for (const text of ['find me a run on friday', 'find me a run but friday works too', "move the run, not friday's yoga", 'not that late'])
    assert.equal(ruledOut(text), undefined, text);
});

test('the rest of the sentence is read as before', () => {
  const r = plan('find me 45 minutes for a run after 6 any day but monday or tuesday');
  assert.deepEqual([r.kind, r.proposed[0].minutes, r.proposed[0].start], ['add', 45, day(2, '20')]);
  const moved = plan("move Thursday's strength to any day but friday");
  assert.notEqual(date(get(moved, 'w2').start), FRIDAY);
});
