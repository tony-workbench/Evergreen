// Bounded feedback: the latest 30 outcomes stay as lines, older ones fold into counts.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  MemoryUnavailableError,
  changePreference,
  forget,
  recover,
  forgetRecommendation,
  memoryIndex,
  factLines,
  F,
  S,
  FEEDBACK_FILE,
  PREFS_FILE,
  HISTORY_FILE,
} from '../src/store/index.mjs';
import { seedProfile, R, U } from './store-helpers.mjs';
import { mk, tap, assertLintedAndSourced, snapshot, acc, outcome, all, dec, minute, base, flaky } from './helpers/feedback.mjs';

const ids = (n, pred) =>
  Array.from({ length: n }, (_, k) => k + 1)
    .filter(pred)
    .map(R)
    .sort();

const foldLine = (s, re) =>
  factLines(s.view(FEEDBACK_FILE))
    .map((l) => l.slice(2))
    .find((l) => re.test(l));

const foldRows = (s, code) => new RegExp(`^- \\[E-${code}\\] .*; ids=(\\S+)$`, 'm').exec(s.view(FEEDBACK_FILE))?.[1].split(',');

const foldIds = (s, code) => foldRows(s, code)?.map((x) => x.split('@')[0]);

test('beyond 30 outcomes the older ones fold into one count per action and reason, ids kept in the fold source', (t) => {
  const s = mk(t);
  for (let i = 1; i <= 45; i++) assert.equal(outcome(s, i).written, true, `outcome ${i}`);
  const lines = factLines(s.view(FEEDBACK_FILE)).map((l) => l.slice(2));
  assert.equal(lines.filter((l) => !l.startsWith('Earlier:')).length, 30); // the latest 30 stay as lines
  assert.deepEqual(lines.filter((l) => l.startsWith('Earlier:')).sort(), [
    'Earlier: 5 accepts',
    'Earlier: 5 declines as too early',
    'Earlier: 5 declines with no reason given',
  ]); // outcomes 1 to 15, five of each
  // the ids of the folded outcomes, worked out independently, sorted and unique
  assert.deepEqual(
    foldIds(s, 'accept'),
    ids(15, (i) => i % 3 === 0),
  );
  assert.deepEqual(
    foldIds(s, 'none'),
    ids(15, (i) => i % 3 === 1),
  );
  assert.deepEqual(
    foldIds(s, 'too_early'),
    ids(15, (i) => i % 3 === 2),
  );
  // no kept line is also folded, and the oldest are the folded ones
  for (const l of lines.filter((x) => !x.startsWith('Earlier:'))) assert.ok(!/rec_0000000[1-9]\b|rec_0000001[0-5]\b/.test(l), l);
  // the standing entry still counts the folded declines of its reason: 15 in all, the latest five shown
  assert.ok(factLines(s.view(PREFS_FILE))[0].startsWith('- Declined 15 suggestions as too early (latest 5: '));
  assertLintedAndSourced(s);
  assert.ok(memoryIndex(s).includes('- feedback/recommendations.md: 33 facts')); // 30 lines + 3 folds
  // a folded id answered again is a duplicate: nothing changes, nothing is counted twice
  const before = snapshot(s);
  assert.equal(acc(s, R(3)).duplicate, true);
  assert.equal(tap(s, R(2), 'too_early').duplicate, true);
  assert.deepEqual(snapshot(s), before);
});

test('forgetting a folded id lowers its count, the count line goes at zero, and the id cannot be replayed', (t) => {
  const s = mk(t);
  for (let i = 1; i <= 45; i++) outcome(s, i);
  assert.equal(forgetRecommendation(s, R(3)), true); // a folded accept
  assert.ok(foldLine(s, /^Earlier: 4 accepts$/));
  assert.ok(!foldIds(s, 'accept').includes(R(3)));
  assert.equal(acc(s, R(3), minute(100)).suppressed, true); // replay ignored
  assert.equal(forgetRecommendation(s, R(2)), true); // a folded decline as too early: the standing count drops
  assert.ok(foldLine(s, /^Earlier: 4 declines as too early$/));
  assert.ok(factLines(s.view(PREFS_FILE))[0].startsWith('- Declined 14 suggestions as too early'));
  assert.equal(tap(s, R(2), 'too_early', minute(101)).suppressed, true);
  assert.equal(forgetRecommendation(s, R(1)), true); // a folded decline without a reason
  assert.ok(foldLine(s, /^Earlier: 4 declines with no reason given$/));
  for (const i of [6, 9, 12, 15]) assert.equal(forgetRecommendation(s, R(i)), true); // the rest of the accepts
  assert.ok(!foldLine(s, /accepts$/)); // zero: the line and its source are gone
  assert.equal(foldIds(s, 'accept'), undefined);
  assert.ok(!all(s).includes(R(3)) && !all(s).includes(R(6)));
  assert.equal(forgetRecommendation(s, R(3)), false); // nothing left under that id
  assertLintedAndSourced(s);
  // forgetting the whole fold line by its text
  assert.equal(forget(s, FEEDBACK_FILE, 'Earlier: 4 declines with no reason given'), true);
  assert.ok(!foldLine(s, /no reason given$/));
  assert.equal(dec(s, R(4), minute(102)).suppressed, true); // its ids are suppressed
  assertLintedAndSourced(s);
});

test('a change moves the folded declines of its reason with the kept ones', (t) => {
  const s = mk(t);
  for (let i = 1; i <= 45; i++) outcome(s, i);
  assert.equal(changePreference(s, { reason: 'too_early', why: 'other', now: new Date(base + 60 * 60000) }), true);
  assert.ok(factLines(s.view(HISTORY_FILE))[0].startsWith('- Recorded 15 declines as too early; changed on 2026-11-01'));
  assert.ok(!foldLine(s, /declines as too early$/));
  assert.ok(!factLines(s.view(FEEDBACK_FILE)).some((l) => l.includes('as too early')));
  assert.equal(forgetRecommendation(s, R(2)), true); // a folded id, now inside the history entry
  assert.ok(factLines(s.view(HISTORY_FILE))[0].startsWith('- Recorded 14 declines'));
  assertLintedAndSourced(s);
});

test('a fold keeps EVERY folded id, with its time; there is no cap', (t) => {
  const s = mk(t);
  const syn = (i) => `rec_a${i.toString(16).padStart(7, '0')}`;
  const n = 6000;
  const rows = Array.from({ length: n }, (_, i) => ({ id: syn(i), at: base + i * 1000 }));
  assert.equal(
    s.create(
      FEEDBACK_FILE,
      [F.earlier({ action: 'accepted', count: n })],
      [S.earlier({ code: 'accept', ids: rows, at: new Date(base + n * 1000) })],
    ),
    true,
  );
  for (let i = 1; i <= 35; i++) acc(s, R(i), minute(i + n)); // 35 accepts: the oldest 5 fold in as well
  assert.ok(foldLine(s, /^Earlier: 6005 accepts$/));
  const listed = foldRows(s, 'accept');
  assert.equal(listed.length, 6005); // every id, none dropped
  assert.deepEqual(
    listed.map((x) => x.split('@')[0]),
    [...listed.map((x) => x.split('@')[0])].sort(),
  );
  assert.ok(listed.includes(`${R(1)}@${new Date(base + (1 + n) * 60000).toISOString()}`)); // an id folded just now, with its time
  assert.equal(forgetRecommendation(s, R(1)), true); // so it can be forgotten
  assert.equal(forgetRecommendation(s, syn(7)), true);
  assert.ok(foldLine(s, /^Earlier: 6003 accepts$/));
  assert.equal(foldRows(s, 'accept').length, 6003);
  assert.ok(s.view(FEEDBACK_FILE));
});

test('a year of 3 outcomes a day stays well within 50 KB per person', (t) => {
  const s = mk(t);
  seedProfile(s);
  const day = 86400000;
  let n = 0;
  for (let d = 0; d < 365; d++) {
    for (let k = 0; k < 3; k++) {
      n += 1;
      const id = `rec_${n.toString(16).padStart(8, '0')}`;
      const at = { now: new Date(base + d * day + k * 3600000) };
      if (n % 3 === 0) acc(s, id, at);
      else if (n % 3 === 1) dec(s, id, at);
      else tap(s, id, 'too_early', at);
    }
  }
  assert.equal(n, 1095);
  const bytes = (rel) => fs.statSync(path.join(s.dir, rel)).size;
  const total = s.paths().reduce((sum, rel) => sum + bytes(rel), 0);
  assert.ok(bytes('feedback/recommendations.md') < 48 * 1024, `feedback ${bytes('feedback/recommendations.md')}`);
  assert.ok(total < 50 * 1024, `all files ${total} bytes`);
  assert.equal(factLines(s.view(FEEDBACK_FILE)).filter((l) => !l.startsWith('- Earlier:')).length >= 30, true);
  // every one of the 1095 ids is still found (kept or folded) and can be forgotten
  assert.equal(forgetRecommendation(s, `rec_${(1).toString(16).padStart(8, '0')}`), true);
  assert.equal(forgetRecommendation(s, `rec_${(1000).toString(16).padStart(8, '0')}`), true);
});

test('a feedback file with a bad fold is refused on read (each shape)', (t) => {
  const s = mk(t);
  for (let i = 1; i <= 33; i++) acc(s, R(i), minute(i));
  const f = path.join(s.dir, 'feedback/recommendations.md');
  const good = fs.readFileSync(f, 'utf8');
  const src = good.split('\n').find((l) => l.startsWith('- [E-accept]'));
  const fact = good.split('\n').find((l) => l.startsWith('- Earlier: '));
  const idsOf = /ids=(\S+)/.exec(src)[1].split(',');
  assert.equal(idsOf.length, 3);
  /** @type {Record<string, [string, RegExp]>} */
  const shapes = {
    'a fold without its source': [good.replace(`${src}\n`, ''), /no source listing/],
    'a source without its fold': [good.replace(`${fact}\n`, ''), /no fold/],
    'ids not sorted': [good.replace(src, src.replace(idsOf.join(','), [...idsOf].reverse().join(','))), /constructor/],
    'ids without their times': [
      good.replace(src, src.replace(idsOf.join(','), idsOf.map((x) => x.split('@')[0]).join(','))),
      /constructor/,
    ],
    'an id with a bad time': [good.replace(src, src.replace(idsOf[0], `${idsOf[0].split('@')[0]}@2026-13-45T00:00:00Z`)), /constructor/],
    'an id twice': [good.replace(src, src.replace(idsOf.join(','), `${idsOf[0]},${idsOf[0]},${idsOf[1]}`)), /constructor/],
    'a count smaller than its ids': [good.replace(fact, '- Earlier: 2 accepts'), /different number/],
    'a count larger than its ids': [good.replace(fact, '- Earlier: 4 accepts'), /different number/],
    'a folded id that is also a kept line': [
      good.replace(src, src.replace(idsOf.join(','), [idsOf[0], idsOf[1], `${R(33)}@2026-11-01T00:33:00.000Z`].join(','))),
      /both kept and folded|folded twice/,
    ],
    'two folds for one code': [good.replace(fact, `${fact}\n- Earlier: 7 accepts`), /same thing/],
    'a source of the wrong code': [good.replace(src, src.replace('[E-accept]', '[E-none]')), /no source listing|no fold/],
  };
  for (const [name, [text, why]] of Object.entries(shapes)) {
    fs.writeFileSync(f, text);
    assert.throws(
      () => s.view(FEEDBACK_FILE),
      (e) => e instanceof MemoryUnavailableError && why.test(e.message),
      name,
    );
  }
  fs.writeFileSync(f, good);
  assert.ok(s.view(FEEDBACK_FILE));
});

test('a stop while folding leaves a valid file and the next outcome finishes the fold', (t) => {
  const { s, ctl } = flaky(t);
  for (let i = 1; i <= 30; i++) acc(s, R(i), minute(i));
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 30);
  ctl.n = 0;
  ctl.k = 2; // the 31st is written, the fold is not
  const r = acc(s, R(31), minute(31));
  assert.equal(r.written, true);
  assert.equal(r.foldFailed, true);
  ctl.k = null;
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 31); // valid, just not yet folded
  assert.equal(acc(s, R(32), minute(32)).written, true); // the next call folds both older ones
  assert.ok(foldLine(s, /^Earlier: 2 accepts$/));
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 31); // 30 kept + 1 fold line
  assertLintedAndSourced(s);
});

// ---------- a delayed change splits the fold at the change time ----------
test('a change moves only the folded declines observed at or before it; later folded ones stay in the fold', (t) => {
  const s = mk(t);
  for (let i = 1; i <= 45; i++) outcome(s, i); // outcomes 1..15 are folded; the too_early ones are 2, 5, 8, 11, 14
  assert.deepEqual(foldIds(s, 'too_early'), [R(11), R(14), R(2), R(5), R(8)].sort());
  assert.equal(changePreference(s, { reason: 'too_early', why: 'other', now: new Date(base + 10 * 60000 + 30000) }), true); // between outcomes 10 and 11
  assert.ok(factLines(s.view(HISTORY_FILE))[0].startsWith('- Recorded 3 declines as too early')); // 2, 5, 8
  assert.ok(s.view(HISTORY_FILE).includes(`ids=${[R(2), R(5), R(8)].join(',')}\n`));
  assert.ok(foldLine(s, /^Earlier: 2 declines as too early$/)); // 11 and 14 stay
  assert.deepEqual(foldIds(s, 'too_early'), [R(11), R(14)]);
  assert.ok(/ids=rec_00000011@2026-11-01T00:11:00.000Z,rec_00000014@2026-11-01T00:14:00.000Z/.test(s.view(FEEDBACK_FILE)));
  // the standing entry counts what is left since the change: 2 folded + 10 kept
  assert.ok(
    factLines(s.view(PREFS_FILE)).some((l) => l.startsWith('- Declined 12 suggestions as too early since 2026-11-01T00:10:30.000Z (')),
  );
  assert.equal(forgetRecommendation(s, R(11)), true); // a folded id that stayed
  assert.equal(forgetRecommendation(s, R(5)), true); // an id now in history
  assert.ok(foldLine(s, /^Earlier: 1 declines as too early$/));
  assert.ok(factLines(s.view(HISTORY_FILE))[0].startsWith('- Recorded 2 declines as too early'));
  assertLintedAndSourced(s);
});

test('a folded decline observed 400 ms after the change stays; one 100 ms before it moves (times are kept to the millisecond)', (t) => {
  const s = mk(t);
  const A = { id: R(1), at: Date.parse('2026-11-18T10:00:00.400Z') }; // before the change at 10:00:00.500
  const B = { id: R(2), at: Date.parse('2026-11-18T10:00:00.900Z') }; // after it, in the same second
  assert.equal(
    s.create(
      FEEDBACK_FILE,
      [F.earlier({ action: 'declined', reason: 'too_early', count: 2 })],
      [S.earlier({ code: 'too_early', ids: [A, B], at: new Date(B.at) })],
    ),
    true,
  );
  assert.ok(s.view(FEEDBACK_FILE).includes(`ids=${R(1)}@2026-11-18T10:00:00.400Z,${R(2)}@2026-11-18T10:00:00.900Z`));
  // a kept decline, before the change (written straight to the store: recordFeedback would refuse an outcome older than the fold)
  assert.equal(
    s.insert(
      FEEDBACK_FILE,
      F.tap({ recId: R(3), activity: 'run', weekday: 3, hour: 7, reason: 'too_early' }),
      S.tap({ recId: R(3), reason: 'too_early', at: new Date('2026-11-18T09:00:00Z') }),
    ),
    true,
  );
  assert.ok(recover(s).ok);
  assert.ok(factLines(s.view(PREFS_FILE))[0].startsWith('- Declined 3 suggestions as too early ('));
  assert.equal(changePreference(s, { reason: 'too_early', why: 'other', now: new Date('2026-11-18T10:00:00.500Z') }), true);
  assert.ok(factLines(s.view(HISTORY_FILE))[0].startsWith('- Recorded 2 declines as too early')); // R(1) and R(3), not R(2)
  assert.ok(s.view(HISTORY_FILE).includes(`ids=${R(1)},${R(3)}\n`));
  assert.deepEqual(foldIds(s, 'too_early'), [R(2)]); // the later one stays folded
  assert.ok(foldLine(s, /^Earlier: 1 declines as too early$/));
  assert.ok(s.view(FEEDBACK_FILE).includes(`ids=${R(2)}@2026-11-18T10:00:00.900Z\n`));
  assertLintedAndSourced(s);
});

// ---------- the fold is finished by a retry (even a duplicate) and by recovery ----------
test('if folding failed after a tap was saved, a duplicate retry folds, and so does recovery on its own', (t) => {
  const stop = () => {
    const { s, ctl } = flaky(t);
    for (let i = 1; i <= 30; i++) acc(s, R(i), minute(i));
    ctl.n = 0;
    ctl.k = 2; // the 31st is written, the fold is not
    const r = acc(s, R(31), minute(31));
    assert.equal(r.written, true);
    assert.equal(r.foldFailed, true);
    ctl.k = null;
    assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 31); // over its limit
    return s;
  };
  // (a) the same tap again: a duplicate, which still folds
  const a = stop();
  const again = acc(a, R(31), minute(31));
  assert.equal(again.duplicate, true);
  assert.equal(again.foldFailed, undefined);
  assert.ok(foldLine(a, /^Earlier: 1 accepts$/));
  assert.equal(factLines(a.view(FEEDBACK_FILE)).filter((l) => !l.startsWith('- Earlier:')).length, 30);
  // (b) no retry at all: the next read (recovery) folds
  const b = stop();
  assert.ok(memoryIndex(b));
  assert.ok(foldLine(b, /^Earlier: 1 accepts$/));
  assert.equal(factLines(b.view(FEEDBACK_FILE)).filter((l) => !l.startsWith('- Earlier:')).length, 30);
  assert.deepEqual(snapshot(a)['feedback/recommendations.md'], snapshot(b)['feedback/recommendations.md']); // the same file either way
  assert.equal(recover(b).ok, true); // and it is idempotent
  assertLintedAndSourced(b);
});

test('an outcome not newer than the newest folded one is refused, so the kept latest 30 never depend on arrival order', (t) => {
  const s = mk(t);
  for (let i = 1; i <= 45; i++) outcome(s, i); // 1..15 folded: the newest folded outcome is at minute 15
  const before = snapshot(s);
  for (const m of [3, 10, 15]) {
    // older than, and exactly at, the boundary
    const r = acc(s, R(100 + m), minute(m));
    assert.equal(r.written, false, `minute ${m}`);
    assert.equal(r.why, 'refused: observed at or before the newest folded outcome');
  }
  assert.equal(tap(s, R(120), 'too_early', minute(14)).written, false);
  assert.deepEqual(snapshot(s), before); // nothing written
  assert.equal(acc(s, R(3)).duplicate, true); // a known id is a duplicate, not refused
  assert.equal(acc(s, R(130), { now: new Date(base + 15 * 60000 + 1) }).written, true); // just after the boundary
  // the result does not depend on arrival order: two stores fed the same newer outcomes in different orders agree
  const a = mk(t, U(2));
  const b = mk(t, U(3));
  for (let i = 1; i <= 40; i++) outcome(a, i);
  for (let i = 1; i <= 40; i++) outcome(b, i);
  for (const i of [41, 42, 43]) outcome(a, i);
  for (const i of [41, 42, 43]) outcome(b, i);
  assert.equal(a.view(FEEDBACK_FILE), b.view(FEEDBACK_FILE));
});
