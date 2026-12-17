// Changes over several files: the journal, a stop at any step, damaged files and leftover temporary files.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  MemoryUnavailableError,
  validateJournal,
  changePreference,
  forget,
  forgetDerived,
  restoreDerived,
  recover,
  forgetRecommendation,
  memoryIndex,
  factLines,
  F,
  TEMP_SUFFIX,
  FEEDBACK_FILE,
  PREFS_FILE,
  HISTORY_FILE,
} from '../src/store/index.mjs';
import { MemoryStore, tempRoot, cleanup, NOW, seedProfile, cov, ROLL_SRC, R, U } from './store-helpers.mjs';
import { tap, flaky, changeScenario, changeOp, mk, snapshot, assertLintedAndSourced, base, outcome } from './helpers/feedback.mjs';

test('any other call also finishes a pending journal', (t) => {
  const { s, ctl } = flaky(t);
  changeScenario(s);
  ctl.n = 0;
  ctl.k = 4;
  changeOp(s);
  ctl.k = null;
  assert.notEqual(s.readJournal(), null);
  const r = tap(s, R(209), 'too_hard'); // recordFeedback runs recovery first
  assert.equal(r.written, true);
  assert.equal(s.readJournal(), null);
  assert.ok(s.view(PREFS_FILE).includes('At the change on'));
  assert.ok(!factLines(s.view(FEEDBACK_FILE)).some((l) => l.includes('too early')));
});

test('recover is a no-op without a journal and reports a damaged journal', (t) => {
  const s = mk(t);
  assert.deepEqual(recover(s), { ok: true, applied: null });
  fs.writeFileSync(path.join(s.dir, 'journal.json'), '{"op":"rm -rf"}\n');
  assert.equal(recover(s).ok, false);
  assert.equal(tap(s, R(1)).written, false);
});

test('fail closed: while a journal cannot be recovered, no memory text can be read', (t) => {
  const { s, ctl } = flaky(t);
  changeScenario(s);
  assert.ok(memoryIndex(s).includes('Declined 2 suggestions as too early'));
  ctl.n = 0;
  ctl.k = 2; // the forget starts, then the disk goes away
  assert.equal(forget(s, PREFS_FILE, 'Declined 2 suggestions as too early'), false);
  assert.notEqual(s.readJournal(), null);
  assert.ok(fs.readFileSync(path.join(s.dir, 'preferences/workouts.md'), 'utf8').includes('too early')); // still on disk
  // recovery keeps failing: nothing readable, nothing leaks
  assert.throws(() => memoryIndex(s), MemoryUnavailableError);
  assert.throws(() => s.view(PREFS_FILE), MemoryUnavailableError);
  assert.throws(() => s.view(FEEDBACK_FILE), MemoryUnavailableError);
  assert.throws(() => s.paths(), MemoryUnavailableError);
  let leaked = '';
  try {
    leaked = memoryIndex(s);
  } catch (e) {
    leaked = String(/** @type {Error} */ (e).message);
  }
  assert.ok(!/Declined|too early/.test(leaked));
  // once the disk is back, the next read finishes the forget and the preference never shows
  ctl.k = null;
  const p = memoryIndex(s);
  assert.ok(!/too early/.test(p));
  assert.equal(s.readJournal(), null);
});

test('fail closed: a journal that is damaged blocks the index', (t) => {
  const s = mk(t);
  changeScenario(s);
  fs.writeFileSync(path.join(s.dir, 'journal.json'), '{"op":"forget_reason","reason":"../../x","at":"now"}\n');
  assert.throws(() => memoryIndex(s), MemoryUnavailableError);
  assert.throws(() => s.view(PREFS_FILE), MemoryUnavailableError);
});

test('fail closed: a damaged forgotten.json blocks feedback, forget, change and the index', (t) => {
  const s = mk(t);
  changeScenario(s);
  forget(s, FEEDBACK_FILE, `Declined 1 run suggested for Wed 07:00 as too early (recommendation ${R(1)})`);
  fs.writeFileSync(path.join(s.dir, 'forgotten.json'), '{"oops":1}');
  assert.throws(() => tap(s, R(1)), MemoryUnavailableError); // a forgotten id cannot be replayed
  assert.throws(() => tap(s, R(50)), MemoryUnavailableError);
  assert.throws(() => memoryIndex(s), MemoryUnavailableError);
  assert.throws(() => forget(s, PREFS_FILE, 'Declined'), MemoryUnavailableError);
  assert.throws(() => changeOp(s), MemoryUnavailableError);
  assert.ok(!fs.readFileSync(path.join(s.dir, 'feedback/recommendations.md'), 'utf8').includes(R(50)));
});

test('forgetting one derived line is refused; forgetDerived removes the file and nothing recomputes it until restored', (t) => {
  const s = mk(t);
  seedProfile(s);
  const before = s.view('profile');
  assert.equal(forget(s, 'profile', '4-week average'), false);
  assert.match(s.lastError, /refused.*forgetDerived/);
  assert.equal(forget(s, 'rolling', '[daily]'), false);
  assert.equal(s.view('profile'), before);
  assert.equal(forgetDerived(s, 'tap'), false); // only derived kinds
  assert.equal(forgetDerived(s, 'profile'), true);
  assert.equal(s.view('profile'), null);
  assert.ok(!memoryIndex(s).includes('4-week average'));
  // a recompute (create), an insert, a replace: nothing is written
  seedProfile(s);
  assert.equal(s.view('profile'), null);
  assert.equal(s.create('profile', [cov(1)], [ROLL_SRC()]), false);
  assert.equal(s.replaceFacts('profile', [cov(1)], [ROLL_SRC()]), false);
  assert.equal(s.insert('profile', cov(2), ROLL_SRC()), false);
  assert.equal(s.view('profile'), null);
  assert.ok(!memoryIndex(s).includes('4-week average'));
  assert.ok(memoryIndex(s).includes('## health/rolling.md')); // the other derived file is untouched
  // the marker is a hash only, in the validated format, and survives a new store object
  const raw = fs.readFileSync(path.join(s.dir, 'forgotten.json'), 'utf8');
  assert.match(raw, /^\["[0-9a-f]{64}"\]\n$/);
  assert.ok(!/profile|rolling/.test(raw));
  const again = new MemoryStore(path.dirname(s.dir), U(1));
  assert.equal(again.create('profile', [cov(1)], [ROLL_SRC()]), false);
  // restore, then recompute works
  assert.equal(restoreDerived(s, 'profile'), true);
  seedProfile(s);
  assert.ok(memoryIndex(s).includes('4-week average'));
  assert.equal(fs.readFileSync(path.join(s.dir, 'forgotten.json'), 'utf8'), '[]\n');
  assert.equal(restoreDerived(s, 'tap'), false);
});

test('forgetting a derived file does not disturb forgotten recommendation ids', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3), 'too_long');
  forget(s, PREFS_FILE, 'Declined 2 suggestions as too early');
  seedProfile(s);
  forgetDerived(s, 'rolling');
  restoreDerived(s, 'rolling');
  assert.equal(tap(s, R(1)).written, false); // still suppressed
  assert.equal(JSON.parse(fs.readFileSync(path.join(s.dir, 'forgotten.json'), 'utf8')).length, 4); // two ids, each suppressed and marked forgotten
});

test('a journal whose values no constructor accepts cannot be recovered and blocks reads', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  const j = { op: 'change_preference', reason: 'too_early', why: 'other', at: '2026-13-45T00:00:00.000Z', count: 2, ids: [R(1), R(2)] };
  fs.writeFileSync(path.join(s.dir, 'journal.json'), `${JSON.stringify(j)}\n`);
  assert.equal(recover(s).ok, false);
  assert.throws(() => memoryIndex(s), MemoryUnavailableError);
  fs.writeFileSync(path.join(s.dir, 'journal.json'), `${JSON.stringify({ ...j, date: '2026-11-18', count: 1 })}\n`); // a history entry records at least 2 declines
  assert.equal(recover(s).ok, false);
  assert.throws(() => memoryIndex(s), MemoryUnavailableError);
  assert.equal(forget(s, PREFS_FILE, 'Declined'), false);
});

test('forgetDerived is journaled: a stop after any step is finished before anything can be read', (t) => {
  const run = (s) => forgetDerived(s, 'profile');
  const setup = (s) => {
    seedProfile(s);
    tap(s, R(1));
  };
  const clean = flaky(t);
  setup(clean.s);
  clean.ctl.n = 0;
  assert.equal(run(clean.s), true);
  const total = clean.ctl.n;
  const want = snapshot(clean.s);
  assert.ok(total >= 4, `steps: ${total}`); // journal, suppression, delete, journal removal
  assert.ok(!('about-user/profile.md' in want));
  for (let k = 1; k <= total; k++) {
    const { s, ctl } = flaky(t);
    setup(s);
    ctl.n = 0;
    ctl.k = k;
    assert.equal(run(s), false, `k=${k}`);
    if (k > 1) {
      // the journal is there: nothing can be read, so the forgotten facts cannot be indexed
      assert.throws(() => s.view('profile'), MemoryUnavailableError, `k=${k}`);
      ctl.k = ctl.n; // recovery keeps failing
      assert.throws(() => memoryIndex(s), MemoryUnavailableError, `k=${k}`);
    }
    ctl.k = null;
    if (k === 1) assert.equal(run(s), true); // the journal itself was not written: nothing started, so ask again
    const p = memoryIndex(s); // otherwise the next read finishes the forget
    assert.ok(!p.includes('4-week average'), `k=${k}`);
    assert.equal(s.readJournal(), null);
    assert.equal(s.create('profile', [cov(1)], [ROLL_SRC()]), false);
    assert.deepEqual(snapshot(s), want, `k=${k}`);
  }
});

// ---------- temporary files ----------
const filesWith = (dir, needles) => {
  const hits = [];
  for (const n of fs.readdirSync(dir, { recursive: true })) {
    const f = path.join(dir, String(n));
    if (!fs.statSync(f).isFile()) continue;
    const text = fs.readFileSync(f, 'utf8');
    if (needles.some((x) => text.includes(x))) hits.push(String(n));
  }
  return hits;
};

test('a stop after a temp write cannot leave a forgotten fact on disk: a forget removes every leftover', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3), 'too_long');
  // simulate a crash right after the temp file was written (the target had the old facts)
  fs.copyFileSync(path.join(s.dir, 'preferences/workouts.md'), path.join(s.dir, `preferences/workouts.md${TEMP_SUFFIX}`));
  fs.copyFileSync(path.join(s.dir, 'feedback/recommendations.md'), path.join(s.dir, `feedback/recommendations.md${TEMP_SUFFIX}`));
  fs.writeFileSync(path.join(s.dir, `forgotten.json${TEMP_SUFFIX}`), '[]\n');
  assert.ok(filesWith(s.dir, ['too early']).length >= 4);
  assert.equal(forget(s, PREFS_FILE, 'Declined 2 suggestions as too early'), true);
  assert.deepEqual(filesWith(s.dir, ['too early', 'as too early']), []); // no file anywhere under the user folder
  assert.deepEqual(filesWith(s.dir, [R(1), R(2)]), []);
  assert.deepEqual(s.tempFiles(), []);
  assert.ok(filesWith(s.dir, ['too long']).length >= 1); // the unrelated tap stays
});

test('forgetting a derived file also removes its leftover temp file', (t) => {
  const s = mk(t);
  seedProfile(s);
  fs.copyFileSync(path.join(s.dir, 'about-user/profile.md'), path.join(s.dir, `about-user/profile.md${TEMP_SUFFIX}`));
  assert.equal(forgetDerived(s, 'profile'), true);
  assert.deepEqual(filesWith(s.dir, ['4-week average']), []);
  assert.deepEqual(s.tempFiles(), []);
});

test('leftover temp files are removed on construction and in recover; odd entries are handled safely', (t) => {
  const root = tempRoot();
  t.after(() => cleanup(root));
  const a = new MemoryStore(root, U(1));
  a.create('rolling', [F.thin({ days: 3, endDate: '2026-11-17' })], [ROLL_SRC()]);
  fs.copyFileSync(path.join(a.dir, 'health/rolling.md'), path.join(a.dir, `health/rolling.md${TEMP_SUFFIX}`));
  const b = new MemoryStore(root, U(1)); // a restart
  assert.deepEqual(b.tempFiles(), []);
  fs.writeFileSync(path.join(a.dir, `x.md${TEMP_SUFFIX}`), 'old facts');
  fs.mkdirSync(path.join(a.dir, 'health/nested'));
  fs.writeFileSync(path.join(a.dir, `health/nested/y${TEMP_SUFFIX}`), 'old facts');
  assert.deepEqual(a.tempFiles().length, 2);
  assert.equal(recover(a).ok, true);
  assert.deepEqual(a.tempFiles(), []);
  // a symlink with a temp name is unlinked, never followed
  const outside = path.join(root, 'outside.txt');
  fs.writeFileSync(outside, 'keep me');
  fs.symlinkSync(outside, path.join(a.dir, `link.md${TEMP_SUFFIX}`));
  a.sweepTemps();
  assert.equal(fs.readFileSync(outside, 'utf8'), 'keep me');
  assert.deepEqual(a.tempFiles(), []);
  // a directory with a temp name makes the store unavailable
  fs.mkdirSync(path.join(a.dir, `dir${TEMP_SUFFIX}`));
  assert.throws(() => a.sweepTemps(), MemoryUnavailableError);
  assert.throws(() => memoryIndex(a), MemoryUnavailableError);
});

test('temp files use the store-owned name and never survive a failed write', (t) => {
  const seen = [];
  const s = mk(t, U(1), {
    writeFile: (p, x) => {
      seen.push(path.basename(p));
      fs.writeFileSync(p, x.slice(0, 5));
    },
  });
  assert.equal(s.create('rolling', [F.thin({ days: 3, endDate: '2026-11-17' })], [ROLL_SRC()]), false);
  assert.deepEqual(seen, [`rolling.md${TEMP_SUFFIX}`]);
  assert.deepEqual(s.tempFiles(), []);
});

// ---------- every operation that moves or removes folded or historical ids is journaled ----------
test('forgetting inside a fold or history, forgetting a whole fold and a change are journaled: a stop at any write is finished before any read', (t) => {
  const ops = {
    'a folded id': [
      (s) => forgetRecommendation(s, R(5)),
      (s) => {
        for (let i = 1; i <= 45; i++) outcome(s, i);
      },
    ],
    'a whole fold': [
      (s) => forget(s, FEEDBACK_FILE, 'Earlier: 5 declines as too early'),
      (s) => {
        for (let i = 1; i <= 45; i++) outcome(s, i);
      },
    ],
    'a history id': [
      (s) => forgetRecommendation(s, R(2)),
      (s) => {
        for (let i = 1; i <= 45; i++) outcome(s, i);
        changePreference(s, { reason: 'too_early', why: 'other', now: new Date(base + 60 * 60000) });
      },
    ],
    'a change with a fold': [
      (s) => changePreference(s, { reason: 'too_early', why: 'other', now: new Date(base + 10 * 60000 + 30000) }),
      (s) => {
        for (let i = 1; i <= 45; i++) outcome(s, i);
      },
    ],
    'an id on a line': [
      (s) => forgetRecommendation(s, R(40)),
      (s) => {
        for (let i = 1; i <= 45; i++) outcome(s, i);
      },
    ],
  };
  for (const [name, [run, setup]] of Object.entries(ops)) {
    const clean = flaky(t);
    setup(clean.s);
    clean.ctl.n = 0;
    assert.equal(run(clean.s), true, name);
    const total = clean.ctl.n;
    const want = snapshot(clean.s);
    assert.ok(total >= 3, `${name}: ${total} steps`); // journal, work, journal removal
    assert.ok(!('journal.json' in want));
    for (let k = 1; k <= total; k++) {
      const { s, ctl } = flaky(t);
      setup(s);
      ctl.n = 0;
      ctl.k = k;
      assert.equal(run(s), false, `${name} k=${k}`);
      const late = s.readJournal() === null && k > 1; // only the final recount did not run
      if (late) {
        ctl.k = null;
        assert.ok(memoryIndex(s)); // the next read recounts
        assert.deepEqual(snapshot(s), want, `${name} late k=${k}`);
        continue;
      }
      if (k > 1) {
        assert.notEqual(s.readJournal(), null, `${name} k=${k}: the journal is kept`);
        assert.throws(() => s.view(FEEDBACK_FILE), MemoryUnavailableError, `${name} k=${k}`); // no read until it is finished
        assert.throws(() => s.view(HISTORY_FILE), MemoryUnavailableError, `${name} k=${k}`);
        ctl.k = ctl.n;
        assert.throws(() => memoryIndex(s), MemoryUnavailableError, `${name} k=${k}`);
      }
      ctl.k = null;
      assert.equal(run(s), true, `${name} retry k=${k}`);
      assert.equal(s.readJournal(), null);
      assert.deepEqual(snapshot(s), want, `${name} k=${k}`);
      assertLintedAndSourced(s);
    }
  }
});

test('the new journal operations are validated', () => {
  const at = NOW.toISOString();
  const ok = [
    { op: 'forget_recommendation', id: R(1), at },
    { op: 'forget_fold', code: 'accept', ids: [R(1), R(2)], at },
    { op: 'forget_fold', code: 'none', ids: [R(1)], at },
    { op: 'forget_fold', code: 'too_early', ids: [R(1)], at },
  ];
  for (const j of ok) assert.equal(validateJournal(JSON.stringify(j)), null, JSON.stringify(j));
  const bad = [
    { op: 'forget_recommendation', id: 'heart_rate_180', at },
    { op: 'forget_recommendation', id: R(1), at, extra: 1 },
    { op: 'forget_recommendation', at },
    { op: 'forget_fold', code: 'bored', ids: [R(1)], at },
    { op: 'forget_fold', code: 'accept', ids: ['x'], at },
    { op: 'forget_fold', code: 'accept', at },
    { op: 'forget_fold', code: 'accept', ids: [R(1)], at: 'noon' },
  ];
  for (const j of bad) assert.notEqual(validateJournal(JSON.stringify(j)), null, JSON.stringify(j));
  // a change journal may list thousands of ids (there is no cap) but its count must equal them
  const many = Array.from({ length: 6000 }, (_, i) => `rec_b${i.toString(16).padStart(7, '0')}`);
  assert.equal(
    validateJournal(
      JSON.stringify({
        op: 'change_preference',
        reason: 'too_early',
        why: 'other',
        at: '2026-11-18T10:00:00.000Z',
        count: 6000,
        ids: many,
      }),
    ),
    null,
  );
  assert.notEqual(
    validateJournal(
      JSON.stringify({
        op: 'change_preference',
        reason: 'too_early',
        why: 'other',
        at: '2026-11-18T10:00:00.000Z',
        count: 5999,
        ids: many,
      }),
    ),
    null,
  );
});
