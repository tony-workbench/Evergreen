// Accepted recommendations, and declines without a reason.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  MemoryUnavailableError,
  recordFeedback,
  changePreference,
  forget,
  forgetRecommendation,
  memoryIndex,
  factLines,
  F,
  S,
  FEEDBACK_FILE,
  PREFS_FILE,
  HISTORY_FILE,
} from '../src/store/index.mjs';
import { NOW, R } from './store-helpers.mjs';
import { mk, tap, assertLintedAndSourced, acc, all, dec, flaky } from './helpers/feedback.mjs';
import { wrong } from './helpers/wrong.mjs';

test('an accepted recommendation is stored as an accept with no reason, and is not a decline', (t) => {
  const s = mk(t);
  const r = acc(s, R(1));
  assert.deepEqual(r, { written: true, promoted: null });
  const text = s.view(FEEDBACK_FILE);
  assert.ok(text.includes(`- Accepted 1 run suggested for Wed 07:00 (recommendation ${R(1)})\n`));
  assert.ok(!text.includes('Declined'));
  assert.ok(text.includes(`- [S${R(1)}] type=feedback; ref=recommendation:${R(1)}; observed_at=2026-11-18T12:00:00.000Z\n`)); // no excerpt: no reason
  assert.ok(!text.includes('excerpt='));
  assert.equal(s.view(PREFS_FILE), null);
  assertLintedAndSourced(s);
  // a decline is still a decline, side by side with the accept
  assert.equal(tap(s, R(2)).written, true);
  const facts = factLines(s.view(FEEDBACK_FILE));
  assert.deepEqual(facts.map((l) => l.split(' ')[1]).sort(), ['Accepted', 'Declined']);
  assertLintedAndSourced(s);
});

test('an accept with a reason is rejected; so is a missing or unknown action', (t) => {
  const s = mk(t);
  for (const reason of ['too_early', 'too_late', 'whatever', '', 0, false]) {
    const r = acc(s, R(1), { reason });
    assert.equal(r.written, false, String(reason));
    assert.match(r.why, /no reason/);
  }
  assert.equal(acc(s, R(1), { reason: null }).written, true); // null is "no reason"
  for (const action of [undefined, null, '', 'accept', 'decline', 'ACCEPTED', 'accepted ', 'declined\n', 5, true]) {
    const r = recordFeedback(s, {
      action: wrong(action),
      recId: R(7),
      activity: 'run',
      weekday: 3,
      hour: 7,
      reason: 'too_early',
      now: NOW,
    });
    assert.equal(r.written, false, String(action));
    assert.match(r.why, /action must be accepted or declined/);
  }
  assert.equal(recordFeedback(s, { recId: R(8), activity: 'run', weekday: 3, hour: 7, now: NOW }).written, false); // no action at all
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 1);
});

test('accepts never count toward a standing entry; only declines of one reason do', (t) => {
  const s = mk(t);
  tap(s, R(1));
  for (let i = 10; i < 16; i++) acc(s, R(i)); // six accepts of the same slot
  assert.equal(s.view(PREFS_FILE), null);
  const r = tap(s, R(2), 'too_early', { weekday: 5, hour: 6 });
  assert.equal(r.promoted, 'Declined 2 suggestions as too early (Wed 07:00; Fri 06:00)'); // two declines, not eight
  acc(s, R(20));
  assert.deepEqual(factLines(s.view(PREFS_FILE)), ['- Declined 2 suggestions as too early (Wed 07:00; Fri 06:00)']);
  // one recommendation id has one outcome: an accept after a decline (or the reverse) is a duplicate and changes nothing
  const dup = acc(s, R(1));
  assert.equal(dup.duplicate, true);
  assert.equal(tap(s, R(10)).duplicate, true);
  assert.equal(factLines(s.view(FEEDBACK_FILE)).filter((l) => l.startsWith('- Accepted')).length, 7);
  assert.equal(factLines(s.view(FEEDBACK_FILE)).filter((l) => l.startsWith('- Declined')).length, 2);
  assertLintedAndSourced(s);
});

test('a change of preference leaves the accepts alone', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  acc(s, R(3));
  changePreference(s, { reason: 'too_early', why: 'other', now: NOW });
  assert.deepEqual(factLines(s.view(FEEDBACK_FILE)), [`- Accepted 1 run suggested for Wed 07:00 (recommendation ${R(3)})`]);
  assert.equal(acc(s, R(3)).duplicate, true);
  assertLintedAndSourced(s);
});

test('forget by recommendation id removes either an accept or a decline, and the id cannot be replayed', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3), 'too_long');
  acc(s, R(4));
  acc(s, R(5));
  assert.equal(forgetRecommendation(s, R(4)), true); // an accept
  assert.ok(!all(s).includes(R(4)));
  assert.equal(acc(s, R(4)).written, false); // replay: suppressed
  assert.equal(acc(s, R(4)).suppressed, true);
  assert.equal(tap(s, R(4)).written, false);
  assert.ok(all(s).includes(R(5))); // the other accept stays
  assert.equal(forgetRecommendation(s, R(2)), true); // a decline: the standing entry is recounted
  assert.ok(!all(s).includes(R(2)));
  assert.equal(s.view(PREFS_FILE), null);
  assert.equal(tap(s, R(2)).written, false);
  // by the exact line too, with the prefix API
  assert.equal(forget(s, FEEDBACK_FILE, `Accepted 1 run suggested for Wed 07:00 (recommendation ${R(5)})`), true);
  assert.ok(!all(s).includes(R(5)));
  assert.equal(forgetRecommendation(s, R(99)), false);
  assert.equal(forgetRecommendation(s, 'x'), false);
  assert.equal(forgetRecommendation(s, undefined), false);
  assert.ok(factLines(s.view(FEEDBACK_FILE)).some((l) => l.includes('too long')));
  assertLintedAndSourced(s);
});

test('the sources of accepts and declines must match their facts', (t) => {
  const s = mk(t);
  tap(s, R(1));
  acc(s, R(2));
  const f = path.join(s.dir, 'feedback/recommendations.md');
  const good = fs.readFileSync(f, 'utf8');
  const decl = good.split('\n').find((l) => l.startsWith(`- [S${R(1)}]`));
  const accl = good.split('\n').find((l) => l.startsWith(`- [S${R(2)}]`));
  const bad = [
    good.replace(accl, `${accl}; excerpt=too_early`), // an accept with a reason
    good.replace(decl, decl.replace('; excerpt=too_early', '')), // a decline without one
  ];
  for (const text of bad) {
    fs.writeFileSync(f, text);
    assert.throws(
      () => s.view(FEEDBACK_FILE),
      (e) => e instanceof MemoryUnavailableError && /another reason/.test(e.message),
    );
  }
  fs.writeFileSync(f, good);
  assert.ok(s.view(FEEDBACK_FILE));
  // the same id as an accept and a decline in one file is two facts for one key
  fs.writeFileSync(f, good.replace('## Sources', `- Accepted 1 run suggested for Wed 07:00 (recommendation ${R(1)})\n## Sources`));
  assert.throws(
    () => s.view(FEEDBACK_FILE),
    (e) => e instanceof MemoryUnavailableError && /same thing/.test(e.message),
  );
  // a suppressed id cannot come back as an accept either
  fs.writeFileSync(f, good);
  forgetRecommendation(s, R(2));
  assert.equal(
    s.insert(FEEDBACK_FILE, F.accept({ recId: R(2), activity: 'run', weekday: 3, hour: 7 }), S.accept({ recId: R(2), at: NOW })),
    false,
  );
  assert.match(s.lastError, /forgotten recommendation id/);
});

test('a decline without a reason is stored with its own wording and source; with a reason it is stored as before', (t) => {
  const s = mk(t);
  for (const reason of [undefined, null]) {
    const r = dec(s, R(reason === null ? 2 : 1), { reason });
    assert.deepEqual(r, { written: true, promoted: null });
  }
  const text = s.view(FEEDBACK_FILE);
  assert.ok(text.includes(`- Declined 1 run suggested for Wed 07:00 (recommendation ${R(1)}, no reason given)\n`));
  assert.ok(text.includes(`- [S${R(1)}] type=feedback; ref=recommendation:${R(1)}; observed_at=2026-11-18T12:00:00.000Z\n`)); // no excerpt
  assert.ok(!text.includes('excerpt='));
  assert.equal(dec(s, R(3), { reason: 'too_early' }).written, true);
  assert.ok(s.view(FEEDBACK_FILE).includes(`- Declined 1 run suggested for Wed 07:00 as too early (recommendation ${R(3)})\n`));
  assert.ok(s.view(FEEDBACK_FILE).includes(`excerpt=too_early`));
  assertLintedAndSourced(s);
});

test('an empty, unknown or mistyped reason is refused; only an absent reason means none', (t) => {
  const s = mk(t);
  for (const reason of ['', ' ', 'dislike', 'too early', 'TOO_EARLY', 'toString', '__proto__', 0, false, true, {}, [], NaN]) {
    const r = dec(s, R(1), { reason });
    assert.equal(r.written, false, String(reason));
    assert.equal(r.why, 'the reason must be one of the five, or absent');
  }
  assert.deepEqual(s.paths(), []);
});

test('declines without a reason never promote and are not part of any standing entry', (t) => {
  const s = mk(t);
  for (let i = 1; i <= 6; i++) assert.equal(dec(s, R(i), { hour: 6 + (i % 3) }).promoted, null);
  assert.equal(s.view(PREFS_FILE), null); // six declines, no standing entry
  assert.equal(tap(s, R(10)).promoted, null); // one reasoned decline: still none
  const r = tap(s, R(11), 'too_early', { weekday: 5, hour: 6 });
  assert.equal(r.promoted, 'Declined 2 suggestions as too early (Wed 07:00; Fri 06:00)'); // counts the two reasoned ones only
  dec(s, R(12));
  dec(s, R(13), { reason: undefined });
  assert.deepEqual(factLines(s.view(PREFS_FILE)), ['- Declined 2 suggestions as too early (Wed 07:00; Fri 06:00)']);
  assert.equal(dec(s, R(11), { hour: 9 }).duplicate, true); // one outcome per id, whichever came first
  assert.equal(factLines(s.view(FEEDBACK_FILE)).filter((l) => l.includes('no reason given')).length, 8);
  assertLintedAndSourced(s);
});

test('forget by recommendation id works for a decline without a reason, and the id cannot be replayed', (t) => {
  const s = mk(t);
  dec(s, R(1));
  dec(s, R(2));
  tap(s, R(3));
  tap(s, R(4));
  acc(s, R(5));
  assert.equal(forgetRecommendation(s, R(1)), true);
  assert.ok(!all(s).includes(R(1)));
  assert.equal(dec(s, R(1)).written, false);
  assert.equal(dec(s, R(1)).suppressed, true);
  assert.equal(tap(s, R(1)).written, false);
  assert.equal(forget(s, FEEDBACK_FILE, `Declined 1 run suggested for Wed 07:00 (recommendation ${R(2)}, no reason given)`), true); // by the exact line
  assert.ok(!all(s).includes(R(2)));
  assert.equal(forgetRecommendation(s, R(3)), true); // a reasoned decline: the standing entry is recounted
  assert.equal(s.view(PREFS_FILE), null);
  assert.ok(all(s).includes(R(4)) && all(s).includes(R(5)));
  assertLintedAndSourced(s);
  // the sweeps: a stop in the middle of forgetting a decline without a reason is finished by the next read
  const { s: f, ctl } = flaky(t);
  dec(f, R(1));
  tap(f, R(2));
  tap(f, R(3));
  ctl.n = 0;
  ctl.k = 2;
  assert.equal(forgetRecommendation(f, R(1)), false);
  ctl.k = null;
  assert.ok(!memoryIndex(f).includes('no reason given'));
  assert.ok(!all(f).includes(R(1)));
});

test('a change moves only the reasoned declines; declines without a reason stay as plain counted facts', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  dec(s, R(3));
  dec(s, R(4), { reason: null });
  acc(s, R(5));
  assert.equal(changePreference(s, { reason: 'too_early', why: 'other', now: NOW }), true);
  assert.ok(factLines(s.view(HISTORY_FILE))[0].startsWith('- Recorded 2 declines as too early')); // two, not four
  assert.deepEqual(
    factLines(s.view(FEEDBACK_FILE))
      .map((l) => l.slice(2, 22))
      .sort(),
    ['Accepted 1 run sugge', 'Declined 1 run sugge', 'Declined 1 run sugge'],
  );
  assert.ok(all(s).includes(`${R(3)}, no reason given`) && all(s).includes(R(4)) && all(s).includes(R(5)));
  assert.equal(dec(s, R(3)).duplicate, true); // not moved: still an outcome for its id
  assertLintedAndSourced(s);
});

test('the sources of declines without a reason must match their facts', (t) => {
  const s = mk(t);
  dec(s, R(1));
  tap(s, R(2));
  const f = path.join(s.dir, 'feedback/recommendations.md');
  const good = fs.readFileSync(f, 'utf8');
  const line = good.split('\n').find((l) => l.startsWith(`- [S${R(1)}]`));
  /** @type {[string, RegExp][]} */
  const shapes = [
    [good.replace(line, `${line}; excerpt=too_early`), /another reason/], // a reason that was never given
    [good.replace(`${line}\n`, ''), /no source/],
  ];
  for (const [text, why] of shapes) {
    fs.writeFileSync(f, text);
    assert.throws(
      () => s.view(FEEDBACK_FILE),
      (e) => e instanceof MemoryUnavailableError && why.test(e.message),
    );
  }
  fs.writeFileSync(f, good);
  const tapLine = good.split('\n').find((l) => l.startsWith(`- [S${R(2)}]`));
  fs.writeFileSync(f, good.replace(tapLine, tapLine.replace('; excerpt=too_early', ''))); // a reasoned decline whose source lost its reason
  assert.throws(
    () => s.view(FEEDBACK_FILE),
    (e) => e instanceof MemoryUnavailableError && /another reason/.test(e.message),
  );
});

test('a reasonless decline is stored', (t) => {
  const s = mk(t);
  assert.equal(dec(s, R(1)).written, true);
  assert.ok(s.view(FEEDBACK_FILE).includes('no reason given'));
});
