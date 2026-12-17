// A preference the person changed: what moves to history, and the change as a boundary in time.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  MemoryUnavailableError,
  validateJournal,
  changePreference,
  forget,
  forgetRecommendation,
  memoryIndex,
  factLines,
  F,
  S,
  validateDocument,
  FEEDBACK_FILE,
  PREFS_FILE,
  HISTORY_FILE,
} from '../src/store/index.mjs';
import { DERIVE } from '../src/store/memory-store.mjs';
import { NOW, R, U } from './store-helpers.mjs';
import {
  mk,
  tap,
  later,
  assertLintedAndSourced,
  snapshot,
  flaky,
  changeScenario,
  changeOp,
  all,
  measure,
  acc,
  changeAt,
} from './helpers/feedback.mjs';
import { wrong } from './helpers/wrong.mjs';

const LATEST = new Date('2026-11-26T12:00:00Z');

test('a changed preference moves the counted entry to history with date and reason', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  assert.equal(changePreference(s, { reason: 'too_early', why: 'schedule_change', now: NOW }), true);
  const prefs = s.view(PREFS_FILE);
  assert.ok(
    prefs.includes('- At the change on 2026-11-18T12:00:00.000Z: 2 declines as too early moved to history; new count starts at 0\n'),
  );
  assert.ok(!prefs.includes('Declined 2'));
  const h = s.view(HISTORY_FILE);
  assert.ok(h.includes('- Recorded 2 declines as too early; changed on 2026-11-18T12:00:00.000Z (reason given: schedule change)\n'));
  assert.match(h, /tier=cold/);
});

test('after a change only later taps count again', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  changePreference(s, { reason: 'too_early', why: 'other', now: NOW });
  assert.equal(s.view(FEEDBACK_FILE), null);
  assert.equal(tap(s, R(3), 'too_early', later).promoted, null);
  assert.equal(
    tap(s, R(4), 'too_early', later).promoted,
    'Declined 2 suggestions as too early since 2026-11-18T12:00:00.000Z (Wed 07:00; Wed 07:00)',
  );
});

test('changePreference needs a standing entry, a known reason, a known why and a date', (t) => {
  const s = mk(t);
  const base = { reason: 'too_early', why: 'other', now: NOW };
  assert.equal(changePreference(s, base), false);
  tap(s, R(1));
  tap(s, R(2));
  for (const o of [{ reason: 'nope' }, { why: 'because I said so and 150 bpm' }, { now: undefined }]) {
    assert.equal(changePreference(s, { ...base, ...o }), false, JSON.stringify(o));
  }
  assert.equal(changePreference(s, { ...base, reason: 'too_late' }), false);
  assert.equal(s.view(HISTORY_FILE), null);
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 2);
});

test('the preference-change fact gets its source in the same write', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  changePreference(s, { reason: 'too_early', why: 'goal_change', now: NOW });
  const prefs = s.view(PREFS_FILE);
  assert.ok(
    prefs.includes('- At the change on 2026-11-18T12:00:00.000Z: 2 declines as too early moved to history; new count starts at 0\n'),
  );
  assert.ok(prefs.includes('- [C-too_early] type=chat; ref=preference_change:too_early;'));
  assert.ok(!prefs.includes('[P-too_early]'));
  assert.ok(s.view(HISTORY_FILE).includes('- [H-too_early] type=chat;'));
});

test('ids moved to history by a change cannot be replayed into a new count', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  changePreference(s, { reason: 'too_early', why: 'other', now: NOW });
  assert.equal(tap(s, R(1)).written, false);
  assert.equal(tap(s, R(2)).written, false);
  assert.equal(s.view(FEEDBACK_FILE), null);
});

test('changePreference is recoverable: a failure after any write is finished by the next call', (t) => {
  const clean = flaky(t);
  changeScenario(clean.s);
  clean.ctl.n = 0;
  assert.equal(changeOp(clean.s), true);
  const total = clean.ctl.n;
  const want = snapshot(clean.s);
  assert.ok(total >= 5, `writes: ${total}`);
  assert.ok(!('journal.json' in want));
  for (let k = 1; k <= total; k++) {
    const { s, ctl } = flaky(t);
    changeScenario(s);
    ctl.n = 0;
    ctl.k = k;
    assert.equal(changeOp(s), false, `k=${k}`);
    if (k > 1) assert.notEqual(s.readJournal(), null, `journal kept, k=${k}`); // k=1: the journal itself could not be written
    ctl.k = null;
    assert.equal(changeOp(s), true, `retry k=${k}`);
    assert.deepEqual(snapshot(s), want, `k=${k}`);
    assertLintedAndSourced(s);
  }
});

test('a second change moves the declines since the first one and leaves no standing entry behind', (t) => {
  const s = mk(t);
  const change = (date, now) => changePreference(s, { reason: 'too_early', why: 'schedule_change', now });
  tap(s, R(1));
  tap(s, R(2));
  assert.equal(change('2026-11-18', NOW), true);
  tap(s, R(3), 'too_early', later);
  tap(s, R(4), 'too_early', later);
  assert.ok(
    factLines(s.view(PREFS_FILE)).some((l) => l.startsWith('- Declined 2 suggestions as too early since 2026-11-18T12:00:00.000Z')),
  );
  assert.equal(change('2026-11-19', new Date('2026-11-19T13:00:00Z')), true);
  assert.deepEqual(factLines(s.view(PREFS_FILE)).sort(), [
    '- At the change on 2026-11-18T12:00:00.000Z: 2 declines as too early moved to history; new count starts at 0',
    '- At the change on 2026-11-19T13:00:00.000Z: 2 declines as too early moved to history; new count starts at 0',
  ]);
  assert.equal(s.view(FEEDBACK_FILE), null); // the new taps are gone
  assert.ok(!all(s).includes('[P-too_early]'));
  assert.equal(tap(s, R(3), 'too_early', { now: LATEST }).written, false); // and cannot be replayed
  assertLintedAndSourced(s);
  assert.equal((s.view(PREFS_FILE).match(/\[C-too_early\]/g) || []).length, 1);
  assert.equal(tap(s, R(5), 'too_early', { now: LATEST }).promoted, null); // the count starts again
  assert.equal(change('2026-11-19', new Date('2026-11-19T13:00:00.000Z')), true); // said again with nothing left to move: already done
  assert.equal(change('2026-11-20', new Date('2026-11-20T13:00:00Z')), false); // one decline is not a standing entry: nothing to move
});

test('the preference-change fact is rendered with its counts', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3));
  assert.equal(changePreference(s, { reason: 'too_early', why: 'other', now: NOW }), true);
  assert.deepEqual(factLines(s.view(PREFS_FILE)), [
    '- At the change on 2026-11-18T12:00:00.000Z: 3 declines as too early moved to history; new count starts at 0',
  ]);
  assert.ok(measure(factLines(s.view(PREFS_FILE))[0].slice(2)));
  assert.ok(
    memoryIndex(s).includes('At the change on 2026-11-18T12:00:00.000Z: 3 declines as too early moved to history; new count starts at 0'),
  );
});

test('a history entry must agree with its own change fact: reason, moment and count', (t) => {
  const s = mk(t);
  const at = '2026-11-18T12:00:00.000Z';
  const hsrc = S.history({ reason: 'too_early', changedAt: at, why: 'other', ids: [R(1), R(2), R(3)], at: NOW });
  const csrc = S.change({ reason: 'too_early', at: NOW });
  const change = (n, when = at) =>
    s[DERIVE](() => s.replaceFacts(PREFS_FILE, [F.change({ reason: 'too_early', at: when, count: n })], [csrc]));
  s[DERIVE](() => s.create(HISTORY_FILE, [F.history({ reason: 'too_early', count: 3, at, why: 'other' })], [hsrc]));
  assert.equal(change(2), true);
  assert.throws(() => s.view(HISTORY_FILE), MemoryUnavailableError); // 3 recorded, the change says 2
  assert.equal(change(4), true);
  assert.throws(() => s.view(HISTORY_FILE), MemoryUnavailableError); // 4 is not 3 either: the counts are equal, not "at least"
  change(3);
  assert.ok(s.view(HISTORY_FILE));
  change(3, '2026-11-18T12:00:00.001Z'); // another moment: no matching change
  assert.throws(() => s.view(HISTORY_FILE), MemoryUnavailableError);
});

// ---------- a standing entry after a change says it counts only taps since the change ----------
test('after a change the standing entry says since when it counts; without a change the wording is as before', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3), 'too_long');
  tap(s, R(4), 'too_long');
  assert.deepEqual(factLines(s.view(PREFS_FILE)).sort(), [
    '- Declined 2 suggestions as too early (Wed 07:00; Wed 07:00)',
    '- Declined 2 suggestions as too long (Wed 07:00; Wed 07:00)',
  ]);
  changePreference(s, { reason: 'too_early', why: 'other', now: NOW });
  tap(s, R(5), 'too_early', { weekday: 3, hour: 7, ...later });
  tap(s, R(6), 'too_early', { weekday: 5, hour: 6, ...later });
  const prefs = factLines(s.view(PREFS_FILE));
  assert.ok(prefs.includes('- Declined 2 suggestions as too early since 2026-11-18T12:00:00.000Z (Wed 07:00; Fri 06:00)'));
  assert.ok(prefs.includes('- Declined 2 suggestions as too long (Wed 07:00; Wed 07:00)')); // another reason: unchanged wording
  assert.ok(memoryIndex(s).includes('as too early since 2026-11-18T12:00:00.000Z ('));
  assertLintedAndSourced(s);
  // a third decline keeps the date; a second change moves it
  tap(s, R(7), 'too_early', later);
  assert.ok(
    factLines(s.view(PREFS_FILE)).some((l) => l.startsWith('- Declined 3 suggestions as too early since 2026-11-18T12:00:00.000Z (')),
  );
  changePreference(s, { reason: 'too_early', why: 'goal_change', now: new Date('2026-11-25T09:00:00Z') });
  tap(s, R(8), 'too_early', { now: LATEST });
  tap(s, R(9), 'too_early', { now: LATEST });
  assert.ok(
    factLines(s.view(PREFS_FILE)).some((l) => l.startsWith('- Declined 2 suggestions as too early since 2026-11-25T09:00:00.000Z (')),
  );
  assertLintedAndSourced(s);
  // forgetting the preference removes the change too, so the wording goes back to the plain one
  forget(s, PREFS_FILE, 'Declined 2 suggestions as too early since 2026-11-25T09:00:00.000Z');
  tap(s, R(21));
  tap(s, R(22));
  assert.ok(factLines(s.view(PREFS_FILE)).includes('- Declined 2 suggestions as too early (Wed 07:00; Wed 07:00)'));
});

test('a standing entry must say "since" exactly when, and as of the date that, a change says', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  changePreference(s, { reason: 'too_early', why: 'other', now: NOW });
  tap(s, R(3), 'too_early', later);
  tap(s, R(4), 'too_early', later);
  const f = path.join(s.dir, 'preferences/workouts.md');
  const good = fs.readFileSync(f, 'utf8');
  assert.ok(good.includes(' since 2026-11-18T12:00:00.000Z ('));
  for (const [name, text] of Object.entries({
    'the date is left out': good.replace(' since 2026-11-18T12:00:00.000Z', ''),
    'a wrong date': good.replace('since 2026-11-18T12:00:00.000Z', 'since 2026-11-17T12:00:00.000Z'),
    'a wrong time on the right date': good.replace('since 2026-11-18T12:00:00.000Z', 'since 2026-11-18T12:00:01.000Z'),
    'a date that is not a change': good.replace('since 2026-11-18T12:00:00.000Z', 'since 2026-12-01T00:00:00.000Z'),
  })) {
    assert.equal(validateDocument(text, 'preferences'), null, name); // the template alone accepts it
    fs.writeFileSync(f, text);
    assert.throws(
      () => s.view(PREFS_FILE),
      (e) => e instanceof MemoryUnavailableError && /does not match the taps/.test(e.message),
      name,
    );
    assert.ok(memoryIndex(s).includes('since 2026-11-18T12:00:00.000Z ('), name); // the recompute repairs it
    assert.equal(s.view(PREFS_FILE), good);
  }
  // "since" with no change at all
  const t2 = mk(t, U(2));
  tap(t2, R(1));
  tap(t2, R(2));
  const f2 = path.join(t2.dir, 'preferences/workouts.md');
  const plain = fs.readFileSync(f2, 'utf8');
  fs.writeFileSync(f2, plain.replace('as too early (', 'as too early since 2026-11-18T12:00:00.000Z ('));
  assert.throws(() => t2.view(PREFS_FILE), MemoryUnavailableError);
});

// ---------- the change is a boundary in time ----------
test('a delayed decline observed at or before the change is refused and writes nothing; later ones count', (t) => {
  const s = mk(t);
  const at = (h) => ({ now: new Date(`2026-11-18T${String(h).padStart(2, '0')}:00:00Z`) });
  tap(s, R(1), 'too_early', at(8));
  tap(s, R(2), 'too_early', at(9));
  assert.equal(changePreference(s, { reason: 'too_early', why: 'other', now: new Date('2026-11-18T12:00:00Z') }), true);
  const before = snapshot(s);
  for (const h of [7, 10, 11, 12]) {
    // before, and exactly at, the change moment
    const r = tap(s, R(30 + h), 'too_early', at(h));
    assert.equal(r.written, false, `hour ${h}`);
    assert.equal(r.why, 'refused: observed at or before the latest change of this preference');
  }
  assert.deepEqual(snapshot(s), before); // nothing written, no marker either
  assert.equal(tap(s, R(40), 'too_early', { now: new Date('2026-11-18T12:00:00.001Z') }).written, true); // just after: counted
  // other reasons are not bounded by this change
  assert.equal(tap(s, R(41), 'too_long', at(8)).written, true);
  // an accept has no reason and is not a decline: not bounded
  assert.equal(acc(s, R(42), at(8)).written, true);
  // a second decline after the change makes the standing entry say since the change, and counts only taps after it
  assert.equal(
    tap(s, R(43), 'too_early', { now: new Date('2026-11-18T13:00:00Z') }).promoted,
    'Declined 2 suggestions as too early since 2026-11-18T12:00:00.000Z (Wed 07:00; Wed 07:00)',
  );
});

test('a change moves only the declines observed at or before its own time', (t) => {
  const s = mk(t);
  const at = (h) => ({ now: new Date(`2026-11-18T${String(h).padStart(2, '0')}:00:00Z`) });
  tap(s, R(1), 'too_early', at(8));
  tap(s, R(2), 'too_early', at(9));
  tap(s, R(3), 'too_early', at(15));
  tap(s, R(4), 'too_early', at(16));
  assert.equal(changePreference(s, { reason: 'too_early', why: 'other', now: new Date('2026-11-18T12:00:00Z') }), true);
  assert.ok(factLines(s.view(HISTORY_FILE))[0].startsWith('- Recorded 2 declines as too early; changed on 2026-11-18')); // 2 moved, not 4
  assert.deepEqual(
    factLines(s.view(FEEDBACK_FILE))
      .map((l) => /recommendation (rec_\d+)/.exec(l)[1])
      .sort(),
    [R(3), R(4)],
  );
  assert.ok(
    factLines(s.view(PREFS_FILE)).includes('- Declined 2 suggestions as too early since 2026-11-18T12:00:00.000Z (Wed 07:00; Wed 07:00)'),
  ); // the later two
  assert.equal(tap(s, R(1), 'too_early', at(20)).written, false); // a moved id cannot be replayed
  assertLintedAndSourced(s);
  // fewer than two declines at or before the change: there is nothing to move
  const u = mk(t, U(2));
  tap(u, R(1), 'too_early', at(8));
  tap(u, R(2), 'too_early', at(15));
  assert.equal(changePreference(u, { reason: 'too_early', why: 'other', now: new Date('2026-11-18T12:00:00Z') }), false);
  assert.equal(u.view(HISTORY_FILE), null);
});

test('the date of a change is the UTC date of its own time; no other date can be given', (t) => {
  const s = mk(t);
  tap(s, R(1), 'too_early', { now: new Date('2026-11-16T08:00:00Z') });
  tap(s, R(2), 'too_early', { now: new Date('2026-11-17T09:00:00Z') });
  // an old parameter is not read: a change on 20 November can only say 20 November
  assert.equal(
    changePreference(s, wrong({ reason: 'too_early', wasTrueUntil: '2026-11-19', why: 'other', now: new Date('2026-11-20T23:30:00Z') })),
    true,
  );
  assert.deepEqual(factLines(s.view(PREFS_FILE)), [
    '- At the change on 2026-11-20T23:30:00.000Z: 2 declines as too early moved to history; new count starts at 0',
  ]);
  assert.ok(factLines(s.view(HISTORY_FILE))[0].includes('changed on 2026-11-20T23:30:00.000Z'));
  assert.ok(!all(s).includes('2026-11-19'));
  // the date follows `now` across midnight UTC
  const u = mk(t, U(2));
  tap(u, R(1), 'too_early', { now: new Date('2026-11-17T08:00:00Z') });
  tap(u, R(2), 'too_early', { now: new Date('2026-11-17T09:00:00Z') });
  assert.equal(changePreference(u, { reason: 'too_early', why: 'other', now: new Date('2026-11-18T00:00:00.000Z') }), true);
  assert.ok(factLines(u.view(PREFS_FILE))[0].includes('At the change on 2026-11-18T00:00:00.000Z:'));
  // the journal carries the change's own moment (to the millisecond) and no separate date
  const j = { op: 'change_preference', reason: 'too_early', why: 'other', at: '2026-11-20T10:00:00.000Z', count: 2, ids: [R(1), R(2)] };
  assert.equal(validateJournal(JSON.stringify(j)), null);
  assert.notEqual(validateJournal(JSON.stringify({ ...j, date: '2026-11-20' })), null);
  assert.notEqual(validateJournal(JSON.stringify({ ...j, at: '2026-11-20T10:00:00Z' })), null);
});

test('the standing sentence states the UTC moment of the change: a decline one second after it counts, one before is refused', (t) => {
  const s = mk(t);
  const when = (iso) => ({ now: new Date(iso) });
  tap(s, R(1), 'too_early', when('2026-11-18T09:00:00Z'));
  tap(s, R(2), 'too_early', when('2026-11-18T10:00:00Z'));
  assert.equal(changePreference(s, { reason: 'too_early', why: 'other', now: new Date('2026-11-18T17:00:00.000Z') }), true);
  // the same calendar date, after the change: counts (the window of the statement is the moment, not the date)
  assert.equal(tap(s, R(3), 'too_early', when('2026-11-18T17:00:01Z')).written, true);
  assert.equal(
    tap(s, R(4), 'too_early', when('2026-11-18T23:59:59Z')).promoted,
    'Declined 2 suggestions as too early since 2026-11-18T17:00:00.000Z (Wed 07:00; Wed 07:00)',
  );
  // before it, even a second before, on the same date: refused
  assert.equal(tap(s, R(5), 'too_early', when('2026-11-18T16:59:59Z')).written, false);
  assert.equal(tap(s, R(6), 'too_early', when('2026-11-18T17:00:00Z')).written, false); // exactly at it
  assert.deepEqual(factLines(s.view(FEEDBACK_FILE)).length, 2);
  assert.ok(factLines(s.view(PREFS_FILE)).some((l) => l.includes('since 2026-11-18T17:00:00.000Z (')));
  assertLintedAndSourced(s);
  // a timestamp that is only a date, or not in UTC form, is not a valid "since"
  for (const since of ['2026-11-18', '2026-11-18T17:00:00Z', '2026-11-18T17:00:00.000+01:00', '2026-13-18T17:00:00.000Z', 'noon', 5, {}]) {
    assert.throws(
      () =>
        F.standing({
          reason: 'too_early',
          count: 2,
          slots: [
            { weekday: 3, hour: 7 },
            { weekday: 3, hour: 7 },
          ],
          since: wrong(since),
        }),
      TypeError,
      String(since),
    );
  }
});

test('two changes of one reason on one day are stored separately, each with its own moment and count', (t) => {
  const s = mk(t);
  const at = (h) => ({ now: new Date(`2026-11-18T${h}:00:00Z`) });
  tap(s, R(1), 'too_early', at('08'));
  tap(s, R(2), 'too_early', at('09'));
  assert.equal(changeAt(s, at('10')), true);
  tap(s, R(3), 'too_early', at('11'));
  tap(s, R(4), 'too_early', at('12'));
  tap(s, R(5), 'too_early', at('12'));
  assert.equal(changeAt(s, at('13')), true);
  // not "4 moved at one change": two changes, 2 and 3
  assert.deepEqual(factLines(s.view(PREFS_FILE)).sort(), [
    '- At the change on 2026-11-18T10:00:00.000Z: 2 declines as too early moved to history; new count starts at 0',
    '- At the change on 2026-11-18T13:00:00.000Z: 3 declines as too early moved to history; new count starts at 0',
  ]);
  assert.deepEqual(factLines(s.view(HISTORY_FILE)).sort(), [
    '- Recorded 2 declines as too early; changed on 2026-11-18T10:00:00.000Z (reason given: other)',
    '- Recorded 3 declines as too early; changed on 2026-11-18T13:00:00.000Z (reason given: other)',
  ]);
  assert.ok(s.view(HISTORY_FILE).includes(`ids=${R(1)},${R(2)}\n`) && s.view(HISTORY_FILE).includes(`ids=${R(3)},${R(4)},${R(5)}\n`));
  // forgetting an id lowers only its own change and history entry
  assert.equal(forgetRecommendation(s, R(3)), true);
  assert.deepEqual(factLines(s.view(PREFS_FILE)).sort(), [
    '- At the change on 2026-11-18T10:00:00.000Z: 2 declines as too early moved to history; new count starts at 0',
    '- At the change on 2026-11-18T13:00:00.000Z: 2 declines as too early moved to history; new count starts at 0',
  ]);
  assert.deepEqual(factLines(s.view(HISTORY_FILE)).sort(), [
    '- Recorded 2 declines as too early; changed on 2026-11-18T10:00:00.000Z (reason given: other)',
    '- Recorded 2 declines as too early; changed on 2026-11-18T13:00:00.000Z (reason given: other)',
  ]);
  assertLintedAndSourced(s);
});

test('a preference change older than the latest change of that preference is refused and changes nothing', (t) => {
  const s = mk(t);
  const at = (h) => ({ now: new Date(`2026-11-18T${h}:00:00Z`) });
  tap(s, R(1), 'too_early', at('08'));
  tap(s, R(2), 'too_early', at('09'));
  assert.equal(changeAt(s, at('12')), true);
  tap(s, R(3), 'too_early', at('13'));
  tap(s, R(4), 'too_early', at('14'));
  const before = snapshot(s);
  for (const h of ['11', '12']) {
    // older, and exactly the same moment
    assert.equal(changeAt(s, at(h)), false, h);
    assert.match(s.lastError, /not later than the latest change of this preference/);
  }
  assert.deepEqual(snapshot(s), before); // the newer change's source and facts are untouched
  assert.ok(s.view(PREFS_FILE).includes('[C-too_early] type=chat; ref=preference_change:too_early; observed_at=2026-11-18T12:00:00.000Z'));
  assert.equal(changeAt(s, at('15')), true); // a later one is fine
  assert.ok(s.view(PREFS_FILE).includes('observed_at=2026-11-18T15:00:00.000Z'));
  // another reason is not bounded by this one
  tap(s, R(5), 'too_long', at('07'));
  tap(s, R(6), 'too_long', at('08'));
  assert.equal(changePreference(s, { reason: 'too_long', why: 'other', now: new Date('2026-11-18T09:00:00Z') }), true);
});
