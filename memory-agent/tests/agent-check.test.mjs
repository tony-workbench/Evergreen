// The check before the daily apply: the same refusals, each with a line for the model, and nothing changed.
import test from 'node:test';
import assert from 'node:assert/strict';
import { checkDaily, MAX_PROPOSALS } from '../src/agent/index.mjs';
import { seed, apply, SLEEP, SLOT, VOLUME, DAY, AT, sha256 } from './helpers/agent-seed.mjs';
import { wrong } from './helpers/wrong.mjs';

const check = (state, proposals, day = DAY) => checkDaily(state, { day, proposals, at: AT, sha256 });

test('the check refuses exactly what the apply refuses, and leaves the state as it was', () => {
  const answers = [
    [],
    [SLEEP, SLOT, VOLUME],
    [{ ...SLEEP, evidenceIds: ['body.dreams'] }, SLOT],
    [SLEEP, SLEEP, { ...SLOT, statement: 'You should run on Sun between 08:00 and 09:00 in 3 of the last 4 weeks.' }],
    [wrong(null), wrong('text'), wrong({ op: 'ADD' }), VOLUME],
  ];
  for (const proposals of answers) {
    const s = seed();
    const checked = check(s, proposals);
    assert.deepEqual(s, seed());
    assert.deepEqual(
      checked.rejected.map(({ index, code, text }) => ({ index, code, text })),
      apply(s, proposals).rejected,
    );
  }
});

test('an unknown evidence id is named, with its proposal and slot; the known ones are not', () => {
  const { rejected } = check(seed(), [SLOT, { ...SLEEP, evidenceIds: ['body.sleep', 'body.dreams', 'a"b'] }]);
  assert.deepEqual([rejected.length, rejected[0].index, rejected[0].slot, rejected[0].code], [1, 1, 'body.sleep', 'unknown_evidence']);
  assert.equal(rejected[0].fix, `Proposal 2 (body.sleep): ${rejected[0].text} Unknown: "body.dreams", "a\\"b".`);
});

test('a problem with the whole answer is one entry without an index', () => {
  const many = Array.from({ length: MAX_PROPOSALS + 1 }, () => SLOT);
  for (const [proposals, code] of [
    [wrong('sorry'), 'bad_proposals'],
    [many, 'too_many_proposals'],
  ]) {
    const r = check(seed(), proposals);
    assert.deepEqual([r.ok, r.rejected.length, r.rejected[0].index, r.rejected[0].slot, r.rejected[0].code], [true, 1, null, null, code]);
  }
  assert.match(check(seed(), many).rejected[0].fix, new RegExp(`at most ${MAX_PROPOSALS}`));
});

test('the check fails only when it cannot run, and an applied day has nothing left to check', () => {
  assert.equal(check(seed(), [SLEEP], '2026-12-01').error.code, 'no_evidence');
  const s = seed();
  apply(s, [SLEEP]);
  assert.deepEqual([check(s, [SLEEP]).alreadyDone, check(s, [SLEEP]).rejected], [true, []]);
});
