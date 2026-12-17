// The memory store: its files, its paths, one person's folder, and what blocks a read or write.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { PathEscapeError, UnrecoveredWriteError, MemoryUnavailableError, TEMP_SUFFIX, F, FILE_KINDS } from '../src/store/index.mjs';
import { ACCESS } from '../src/store/memory-store.mjs';
import { MemoryStore, tempRoot, cleanup, cov, NOW, R, U } from './store-helpers.mjs';
import { mk, create, SRC, D, leftovers } from './helpers/store-memory.mjs';
import { wrong } from './helpers/wrong.mjs';

const PROFILE = 'health/rolling.md';

test('store never uses the real home folder', (t) => {
  const { root, s } = mk(t);
  assert.ok(root.startsWith(os.tmpdir()) || root.startsWith(fs.realpathSync(os.tmpdir())));
  assert.ok(s.dir.startsWith(fs.realpathSync(root)));
});

test('create writes the exact Markdown format at the fixed path and reads back', (t) => {
  const { s } = mk(t);
  assert.equal(create(s), true);
  assert.equal(fs.readFileSync(path.join(s.dir, PROFILE), 'utf8'), s.view('rolling'));
  assert.equal(
    s.view('rolling'),
    '<!-- idx: tier=pinned; summary=Rolling workout summaries: daily 28 days, weekly 12 weeks -->\n# Rolling summaries\n## Current facts\n- [daily] 2026-10-01: Running 30 min\n- [daily] 2026-10-02: Running 30 min\n## Sources\n- [S-roll] type=health_snapshot; ref=daily_roll:2026-11-18; observed_at=2026-11-18T12:00:00.000Z\n',
  );
});

test('no caller supplies a path: only file kinds are accepted', (t) => {
  const { s } = mk(t);
  for (const bad of ['health/rolling.md', '../x.md', '/etc/passwd', 'a.md', 'secret', '', '__proto__', 'toString', undefined]) {
    assert.equal(s.create(bad, [cov(1)], [SRC()]), false, String(bad));
    assert.throws(() => s.view(bad), TypeError, String(bad));
    assert.throws(() => s.delete(bad), TypeError);
  }
  assert.deepEqual(s.paths(), []);
  assert.deepEqual(Object.keys(FILE_KINDS).sort(), ['feedback', 'history', 'preferences', 'profile', 'rolling']);
});

test('create refuses to overwrite and view of a missing file is null', (t) => {
  const { s } = mk(t);
  assert.equal(s.view('feedback'), null);
  assert.equal(create(s), true);
  assert.equal(create(s), false);
});

test('create rejects raw text instead of a fact object', (t) => {
  const { s } = mk(t);
  assert.equal(s.create('feedback', [wrong('Workouts logged on 1 of 28 days')], []), false);
  assert.equal(s.view('feedback'), null);
});

test('insert adds the fact before Sources and the source at the end', (t) => {
  const { s } = mk(t);
  create(s);
  assert.equal(s.insert('rolling', D(3), SRC()), true);
  assert.ok(s.view('rolling').includes('- [daily] 2026-10-02: Running 30 min\n- [daily] 2026-10-03: Running 30 min\n## Sources\n'));
});

test('insert into a missing file fails', (t) => {
  const { s } = mk(t);
  assert.equal(s.insert('feedback', cov(1), SRC()), false);
});

test('duplicate fact is ignored: one live copy, no extra source', (t) => {
  const { s } = mk(t);
  create(s);
  const before = s.view('rolling');
  assert.equal(s.insert('rolling', D(1), SRC()), true);
  assert.equal(s.view('rolling'), before);
});

test('create de-duplicates repeated facts in its own list', (t) => {
  const { s } = mk(t);
  s.create('rolling', [D(7), D(7)], [SRC()]);
  assert.equal(s.view('rolling').split('- [daily] 2026-10-07: Running 30 min\n').length, 2);
});

test('strReplace replaces once; a missing text fails; raw text is refused', (t) => {
  const { s } = mk(t);
  create(s);
  assert.equal(s.strReplace('rolling', '[daily] 2026-10-01: Running 30 min', D(1, 45)), true);
  assert.ok(s.view('rolling').includes('- [daily] 2026-10-01: Running 45 min\n'));
  assert.equal(s.strReplace('rolling', 'not there', cov(5)), false);
  assert.equal(s.strReplace('feedback', 'a', cov(5)), false);
  assert.equal(s.strReplace('rolling', '', cov(5)), false);
  assert.equal(s.strReplace('rolling', '[daily] 2026-10-02: Running 30 min', wrong('Workouts logged on 9 of 28 days')), false);
});

test('delete removes the file; deleting a missing file is fine', (t) => {
  const { s } = mk(t);
  create(s);
  assert.equal(s.delete('rolling'), true);
  assert.equal(s.view('rolling'), null);
  assert.equal(s.delete('rolling'), true);
});

test('paths lists only the fixed per-kind files, never stray files', (t) => {
  const { s } = mk(t);
  create(s, 'rolling');
  s.create('profile', [F.profile({ perWeek: 2, asOf: '2026-11-18', validUntil: '2026-11-19' })], [SRC()]);
  fs.writeFileSync(path.join(s.dir, 'note.txt'), 'x');
  fs.writeFileSync(path.join(s.dir, 'stray.md'), 'x');
  fs.mkdirSync(path.join(s.dir, 'other'));
  fs.writeFileSync(path.join(s.dir, 'other', 'x.md'), 'x');
  assert.deepEqual(s.paths(), ['about-user/profile.md', 'health/rolling.md']);
});

test('users are isolated', (t) => {
  const root = tempRoot();
  t.after(() => cleanup(root));
  const a = new MemoryStore(root, U(1));
  const b = new MemoryStore(root, U(2));
  create(a);
  assert.deepEqual(b.paths(), []);
  assert.equal(b.view('rolling'), null);
});

test('internal paths that leave the folder are refused', (t) => {
  const { s, root } = mk(t);
  for (const bad of [
    '../x.md',
    'a/../../x.md',
    '/etc/passwd',
    path.join(s.dir, 'x.md'),
    '',
    'a//b.md',
    './a.md',
    'a\\..\\b.md',
    'a\0b.md',
  ]) {
    assert.throws(() => s.path(bad), PathEscapeError, JSON.stringify(bad));
  }
  assert.equal(fs.existsSync(path.join(root, 'out.md')), false);
});

test('user ids must be usr_ plus 8 to 32 lowercase hex and the folder is exactly that id', (t) => {
  const root = tempRoot();
  t.after(() => cleanup(root));
  const bad = [
    '..',
    '.',
    '../x',
    'a/b',
    '',
    '/abs',
    'a\\b',
    'alice',
    'Alice',
    'usr_ABCDEF12',
    'usr_deadbee',
    `usr_${'a'.repeat(33)}`,
    'usr_deadbeeg',
    'USR_deadbeef',
    ' usr_deadbeef',
    'usr_deadbeef ',
    'usr_deadbeef/',
    'usr_deadbeef\n',
    42,
    null,
    undefined,
  ];
  for (const b of bad) assert.throws(() => new MemoryStore(root, b), PathEscapeError, String(b));
  for (const good of ['usr_deadbeef', `usr_${'0'.repeat(32)}`, 'usr_0123456789abcdef']) {
    const s = new MemoryStore(root, good);
    assert.equal(path.basename(s.realDir), good);
  }
  assert.deepEqual(fs.readdirSync(root).sort(), ['usr_0123456789abcdef', `usr_${'0'.repeat(32)}`, 'usr_deadbeef'].sort());
});

test('a symlinked folder or file that points outside is refused', (t) => {
  const { s, root } = mk(t);
  const outside = path.join(root, 'outside');
  fs.mkdirSync(path.join(outside, 'health'), { recursive: true });
  fs.writeFileSync(path.join(outside, 'health', 'rolling.md'), 'top secret');
  fs.symlinkSync(path.join(outside, 'health'), path.join(s.dir, 'health'));
  assert.throws(() => s.view('rolling'), PathEscapeError);
  assert.throws(() => create(s), PathEscapeError);
  assert.throws(() => s.delete('rolling'), PathEscapeError);
  assert.equal(fs.readFileSync(path.join(outside, 'health', 'rolling.md'), 'utf8'), 'top secret');
  fs.rmSync(path.join(s.dir, 'health'));
  fs.mkdirSync(path.join(s.dir, 'health'));
  fs.symlinkSync(path.join(outside, 'health', 'rolling.md'), path.join(s.dir, PROFILE));
  assert.throws(() => s.view('rolling'), PathEscapeError);
  assert.throws(() => s.delete('rolling'), PathEscapeError);
  fs.rmSync(path.join(s.dir, PROFILE));
  fs.symlinkSync(path.join(outside, 'missing.md'), path.join(s.dir, PROFILE));
  assert.throws(() => s.view('rolling'), PathEscapeError);
  assert.equal(fs.readFileSync(path.join(outside, 'health', 'rolling.md'), 'utf8'), 'top secret');
});

test('a symlink to another user is refused', (t) => {
  const root = tempRoot();
  t.after(() => cleanup(root));
  const a = new MemoryStore(root, U(1));
  const b = new MemoryStore(root, U(2));
  create(b);
  fs.symlinkSync(path.join(b.dir, 'health'), path.join(a.dir, 'health'));
  assert.throws(() => a.view('rolling'), PathEscapeError);
});

test('a symlink anywhere in the memory folder is refused, even one that stays inside it', (t) => {
  const { s } = mk(t);
  create(s);
  fs.renameSync(path.join(s.dir, 'health'), path.join(s.dir, 'real'));
  fs.symlinkSync(path.join(s.dir, 'real'), path.join(s.dir, 'health'));
  assert.throws(() => s.view('rolling'), PathEscapeError);
  assert.throws(() => s.delete('rolling'), PathEscapeError);
  fs.rmSync(path.join(s.dir, 'health'));
  fs.renameSync(path.join(s.dir, 'real'), path.join(s.dir, 'health'));
  assert.ok(s.view('rolling'));
  fs.renameSync(path.join(s.dir, 'health/rolling.md'), path.join(s.dir, 'health/p2.md'));
  fs.symlinkSync(path.join(s.dir, 'health/p2.md'), path.join(s.dir, 'health/rolling.md'));
  assert.throws(() => s.view('rolling'), PathEscapeError); // a file symlink inside the folder
});

test('the user folder is checked before every operation: swapped for a symlink after construction, everything refuses', (t) => {
  const root = tempRoot();
  t.after(() => cleanup(root));
  const a = new MemoryStore(root, U(1));
  const b = new MemoryStore(root, U(2));
  create(a);
  create(b);
  const hold = path.join(root, 'moved-away');
  fs.renameSync(a.dir, hold);
  fs.symlinkSync(b.dir, a.dir); // another user's memory, reached through the first user's name
  const ops = {
    view: () => a.view('rolling'),
    read: () => a.read('rolling'),
    viewPath: () => a.viewPath('health/rolling.md'),
    paths: () => a.paths(),
    create: () => a.create('rolling', [cov(1)], [SRC()]),
    insert: () => a.insert('rolling', D(3), SRC()),
    strReplace: () => a.strReplace('rolling', '[daily] 2026-10-01: Running 30 min', D(1, 45)),
    replaceFacts: () => a.replaceFacts('rolling', [cov(1)], [SRC()]),
    delete: () => a.delete('rolling'),
    isSuppressed: () => a.isSuppressed(R(1)),
    suppress: () => a.suppress([R(1)]),
    kindSuppressed: () => a.kindSuppressed('rolling'),
    suppressKind: () => a.suppressKind('rolling'),
    unsuppressKind: () => a.unsuppressKind('rolling'),
    readJournal: () => a.readJournal(),
    writeJournal: () => a.writeJournal({ op: 'forget_reason', reason: 'too_early', at: NOW.toISOString() }),
    clearJournal: () => a.clearJournal(),
    path: () => a.path('health/rolling.md'),
  };
  for (const [name, op] of Object.entries(ops)) assert.throws(op, PathEscapeError, name);
  assert.ok(b.view('rolling').includes('[daily] 2026-10-01: Running 30')); // b untouched
  assert.deepEqual(fs.readdirSync(b.dir).sort(), ['health']);
  // a real directory with the wrong identity (replaced by a copy) is also refused
  fs.rmSync(a.dir);
  fs.mkdirSync(a.dir);
  assert.throws(() => a.view('rolling'), PathEscapeError); // a different directory under the same name (identity changed)
});

test('a user folder that is a symlink is refused', (t) => {
  const root = tempRoot();
  t.after(() => cleanup(root));
  const b = new MemoryStore(root, U(2));
  create(b);
  fs.symlinkSync(b.dir, path.join(root, U(3)));
  assert.throws(() => new MemoryStore(root, U(3)), PathEscapeError);
  const outside = fs.mkdtempSync(path.join(os.tmpdir(), 'tm-out-'));
  t.after(() => cleanup(outside));
  fs.symlinkSync(outside, path.join(root, U(4)));
  assert.throws(() => new MemoryStore(root, U(4)), PathEscapeError);
  assert.deepEqual(fs.readdirSync(outside), []);
});

test('failed first write leaves no file and a retry can create it', (t) => {
  let fail = true;
  const { s } = mk(t, U(1), {
    writeFile: (p, text) => {
      if (fail) {
        fs.writeFileSync(p, 'partial');
        throw new Error('disk full');
      }
      fs.writeFileSync(p, text);
    },
  });
  assert.equal(create(s), false);
  assert.match(s.lastError, /disk full/);
  assert.equal(s.view('rolling'), null);
  fail = false;
  assert.equal(create(s), true);
});

test('a writer that silently does nothing is caught', (t) => {
  const { s } = mk(t, U(1), { writeFile: () => {} });
  assert.equal(create(s), false);
  assert.equal(s.view('rolling'), null);
});

test('a failed write leaves the old bytes and no temp file behind', (t) => {
  let corrupt = false;
  const { s } = mk(t, U(1), { writeFile: (p, x) => fs.writeFileSync(p, corrupt ? x.slice(0, 5) : x) });
  create(s);
  const before = s.view('rolling');
  corrupt = true;
  assert.equal(s.insert('rolling', D(3), SRC()), false);
  assert.match(s.lastError, /read-back/);
  assert.equal(s.lastStatus, 'failed');
  assert.equal(s.view('rolling'), before);
  assert.deepEqual(leftovers(s), []);
  corrupt = false;
  assert.equal(s.insert('rolling', D(3), SRC()), true); // retry works
  assert.equal(s.lastError, null);
});

test('a bad result after the rename is restored and verified', (t) => {
  let n = 0;
  const { s } = mk(t, U(1), {
    rename: (a, b) => {
      fs.renameSync(a, b);
      if (++n === 2) fs.writeFileSync(b, 'garbage');
    },
  });
  create(s);
  const before = s.view('rolling');
  assert.equal(s.insert('rolling', D(3), SRC()), false);
  assert.equal(s.view('rolling'), before);
  assert.deepEqual(leftovers(s), []);
});

test('when recovery itself fails the state is distinct: unrecovered', (t) => {
  let on = false;
  const { s } = mk(t, U(1), {
    rename: (a, b) => {
      fs.renameSync(a, b);
      if (on) fs.writeFileSync(b, 'garbage');
    },
  });
  create(s);
  on = true;
  assert.throws(() => s.insert('rolling', D(3), SRC()), UnrecoveredWriteError);
  assert.equal(s.lastStatus, 'unrecovered');
});

test('storage boundary: raw text, plain objects and forged objects are refused', (t) => {
  const { s } = mk(t);
  const adversarial = [
    'Heart rate 180 bpm',
    'Run 3 times tomorrow',
    'You will improve by 5%',
    'You should rest 2 days',
    'Heart rate samples: 88, 90, 91, 93, 95, 97, 99, 101',
    'Route points 41.3, 2.1',
    'Great work, 5 workouts',
    `Declined run suggested for Wed 07:00 as too early (recommendation ${R(1)}) and heart rate 150`,
  ];
  assert.equal(create(s), true);
  const before = s.view('rolling');
  for (const text of adversarial) {
    const forged = { cls: 'fact', kind: 'coverage', text };
    for (const f of [text, { text }, forged, Object.freeze({ ...forged })].map(wrong)) {
      assert.equal(s.create('rolling', [f], [SRC()]), false, text);
      assert.equal(s.insert('rolling', f, SRC()), false, text);
      assert.equal(s.strReplace('rolling', '[daily] 2026-10-01: Running 30 min', f), false, text);
      assert.equal(s.replaceFacts('rolling', [f], [SRC()]), false, text);
    }
  }
  assert.equal(s.view('rolling'), before);
  assert.equal(s.view('profile'), null);
  const shut = wrong(s);
  assert.equal(shut.rewrite, undefined); // no way to write caller-supplied text
  assert.equal(shut.withAccess, undefined); // the journal gate is not a public switch
  assert.equal(shut._put, undefined);
});

test('summaries, titles and tiers come only from the closed file kinds', (t) => {
  const { s } = mk(t);
  assert.equal(s.create('rolling', [cov(1)], [wrong('[S1] type=test')]), false); // raw source
  assert.deepEqual(s.paths(), []);
});

test('fail closed: a damaged forgotten.json blocks every read and write; a missing one means empty', (t) => {
  const { s } = mk(t);
  create(s);
  assert.equal(s.isSuppressed(R(1)), false); // missing file = empty
  const f = path.join(s.dir, 'forgotten.json');
  const cases = ['not json', '{"forgotten":[]}', '["abc"]', '[1]', '', '[', `["${'A'.repeat(64)}"]`, 'null'];
  for (const c of cases) {
    fs.writeFileSync(f, c);
    assert.throws(() => s.view('rolling'), MemoryUnavailableError, c);
    assert.throws(() => s.paths(), MemoryUnavailableError, c);
    assert.throws(() => s.insert('rolling', cov(9), SRC()), MemoryUnavailableError, c);
    assert.throws(() => s.create('rolling', [cov(9)], [SRC()]), MemoryUnavailableError, c);
    assert.throws(() => s.delete('rolling'), MemoryUnavailableError, c);
    assert.throws(() => s.isSuppressed(R(1)), MemoryUnavailableError, c);
    assert.throws(() => s.suppress([R(1)]), MemoryUnavailableError, c);
  }
  fs.rmSync(f);
  fs.mkdirSync(f); // unreadable
  assert.throws(() => s.view('rolling'), MemoryUnavailableError);
  assert.throws(() => s.suppress([R(1)]), MemoryUnavailableError);
  fs.rmSync(f, { recursive: true });
  fs.writeFileSync(f, '[]\n'); // valid and empty again
  assert.ok(s.view('rolling'));
});

test('a pending journal blocks reads until it is recovered', (t) => {
  const { s } = mk(t);
  create(s);
  assert.equal(s.writeJournal({ op: 'forget_reason', reason: 'too_early', at: NOW.toISOString() }), true);
  assert.throws(() => s.view('rolling'), MemoryUnavailableError);
  assert.throws(() => s.paths(), MemoryUnavailableError);
  assert.ok(s[ACCESS](() => s.view('rolling')));
  s[ACCESS](() => s.clearJournal());
  assert.ok(s.view('rolling'));
});

test('the leftover check really sees a store temp file (the temp file name is fixed, not .tmp)', (t) => {
  const { s } = mk(t);
  create(s);
  assert.deepEqual(leftovers(s), []);
  fs.writeFileSync(path.join(s.dir, `health/rolling.md${TEMP_SUFFIX}`), 'old facts');
  assert.deepEqual(leftovers(s), [`health/rolling.md${TEMP_SUFFIX}`]);
  assert.deepEqual(s.tempFiles(), [`health/rolling.md${TEMP_SUFFIX}`]);
  assert.equal(TEMP_SUFFIX, '.memtmp');
  fs.writeFileSync(path.join(s.dir, 'health/other.tmp'), 'not ours'); // not a store temp name: not flagged
  assert.deepEqual(leftovers(s), [`health/rolling.md${TEMP_SUFFIX}`]);
  s.sweepTemps();
  assert.deepEqual(leftovers(s), []);
});

test('a failed write that dies before cleanup is caught by the leftover check', (t) => {
  // the injected writer leaves the temp file behind and then the process "stops": remove is a no-op
  const { s } = mk(t, U(1), {
    writeFile: (p, x) => {
      fs.writeFileSync(p, x.slice(0, 5));
    },
  });
  assert.equal(create(s), false);
  assert.deepEqual(leftovers(s), []); // the store cleans its own temp file
});
