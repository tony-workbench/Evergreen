// Durability: the order of syncs, renames and deletes, and errors of the disk.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  MemoryUnavailableError,
  TEMP_SUFFIX,
  DIR_SYNC_TOLERATED,
  DIR_SYNC_UNSUPPORTED_PLATFORMS,
  toleratedDirSyncError,
} from '../src/store/index.mjs';
import { MemoryStore, tempRoot, cleanup, NOW, U, recording } from './store-helpers.mjs';
import { D, mk, create, SRC, leftovers } from './helpers/store-memory.mjs';

test('a write syncs the temp file, renames it, then syncs the directory, in that order', (t) => {
  const rec = recording();
  const { s } = mk(t, U(1), rec.opts);
  create(s);
  assert.deepEqual(rec.log(s.dir).slice(-4), [
    'writeFile health/rolling.md.memtmp',
    'fsyncFile health/rolling.md.memtmp',
    'rename health/rolling.md.memtmp health/rolling.md',
    'fsyncDir health',
  ]);
  // the new directory itself was made durable (its parent was synced) before the file was written
  const first = rec.log(s.dir);
  assert.ok(first.indexOf('fsyncDir .') >= 0 && first.indexOf('fsyncDir .') < first.indexOf('writeFile health/rolling.md.memtmp'));
  rec.calls.length = 0;
  assert.equal(s.insert('rolling', D(3), SRC()), true); // a directory that already exists
  assert.deepEqual(rec.log(s.dir), [
    'writeFile health/rolling.md.memtmp',
    'fsyncFile health/rolling.md.memtmp',
    'rename health/rolling.md.memtmp health/rolling.md',
    'fsyncDir health',
  ]);
});

test('every delete is followed by a directory sync: a file, the journal, a temp-file sweep, a failed write', (t) => {
  const rec = recording();
  const { s } = mk(t, U(1), rec.opts);
  create(s);
  rec.calls.length = 0;
  assert.equal(s.delete('rolling'), true);
  assert.deepEqual(rec.log(s.dir), ['remove health/rolling.md', 'fsyncDir health']);
  rec.calls.length = 0;
  assert.equal(s.delete('rolling'), true); // already gone: the directory is still synced, so a retry is durable
  assert.deepEqual(rec.log(s.dir), ['fsyncDir health']);
  rec.calls.length = 0;
  assert.equal(s.delete('profile'), true); // no such directory at all: nothing to sync
  assert.deepEqual(rec.log(s.dir), []);
  // the journal: written like any file, deleted with a directory sync
  assert.equal(s.writeJournal({ op: 'forget_reason', reason: 'too_early', at: NOW.toISOString() }), true);
  assert.deepEqual(rec.log(s.dir), [
    'writeFile journal.json.memtmp',
    'fsyncFile journal.json.memtmp',
    'rename journal.json.memtmp journal.json',
    'fsyncDir .',
  ]);
  rec.calls.length = 0;
  assert.equal(s.clearJournal(), true);
  assert.deepEqual(rec.log(s.dir), ['remove journal.json', 'fsyncDir .']);
  // a temp-file sweep
  fs.writeFileSync(path.join(s.dir, `stray.md${TEMP_SUFFIX}`), 'old facts');
  rec.calls.length = 0;
  s.sweepTemps();
  assert.deepEqual(rec.log(s.dir), [`remove stray.md${TEMP_SUFFIX}`, 'fsyncDir .']);
});

test('the cleanup after a failed write is synced too, and the temp file is synced before it is checked', (t) => {
  const rec = recording({ writeFile: (p, x) => fs.writeFileSync(p, x.slice(0, 5)) });
  const { s } = mk(t, U(1), rec.opts);
  assert.equal(create(s), false);
  const log = rec.log(s.dir);
  const i = log.indexOf('remove health/rolling.md.memtmp');
  assert.ok(i > log.indexOf('fsyncFile health/rolling.md.memtmp'));
  assert.equal(log[i + 1], 'fsyncDir health');
  assert.ok(!log.some((l) => l.startsWith('rename'))); // a torn temp file is never renamed into place
});

// ---------- directory-sync errors fail the operation, except the platform's own "not supported" ----------
const failing = (state) => {
  const dirFds = new Set();
  return {
    ...fs,
    openSync: (/** @type {Parameters<typeof fs.openSync>} */ ...a) => {
      const fd = fs.openSync(...a);
      if (fs.fstatSync(fd).isDirectory()) dirFds.add(fd);
      return fd;
    },
    closeSync: (fd) => {
      dirFds.delete(fd);
      return fs.closeSync(fd);
    },
    fsyncSync: (fd) => {
      // only directory syncs fail; file syncs are real
      if (state.code && dirFds.has(fd)) throw Object.assign(new Error(`injected ${state.code}`), { code: state.code });
      return fs.fsyncSync(fd);
    },
  };
};

test('the tolerated directory-sync codes are listed in one place and nothing else is tolerated', () => {
  assert.deepEqual([...DIR_SYNC_TOLERATED], ['ENOTSUP', 'EOPNOTSUPP']);
  assert.deepEqual(Object.keys(DIR_SYNC_UNSUPPORTED_PLATFORMS), ['win32']);
  for (const code of ['ENOTSUP', 'EOPNOTSUPP'])
    for (const platform of ['linux', 'darwin', 'win32']) assert.equal(toleratedDirSyncError(code, platform), true);
  for (const code of ['EACCES', 'EIO', 'ENOSPC', 'EROFS', 'EBADF', 'EINVAL', 'EPERM', 'EISDIR', undefined, 'ENOENT']) {
    assert.equal(toleratedDirSyncError(code, 'linux'), false, `${code} on linux`);
    assert.equal(toleratedDirSyncError(code, 'darwin'), false, `${code} on darwin`);
  }
  for (const code of ['EINVAL', 'EPERM', 'EISDIR']) assert.equal(toleratedDirSyncError(code, 'win32'), true, `${code} on win32`);
  for (const code of ['EACCES', 'EIO', 'ENOSPC']) assert.equal(toleratedDirSyncError(code, 'win32'), false, `${code} on win32`);
});

test('a directory-sync failure fails the write and the delete, and a retry works once the disk is back', (t) => {
  for (const code of ['EACCES', 'EIO', 'EINVAL', 'ENOSPC']) {
    const state = { code: null };
    const { s } = mk(t, U(1), { fsImpl: failing(state), platform: 'linux' });
    state.code = code;
    assert.equal(create(s), false, code); // reported as failed, not as done
    assert.match(s.lastError, new RegExp(code));
    assert.equal(s.lastStatus, 'failed');
    state.code = null;
    assert.equal(create(s), true, code); // the retry works
    state.code = code;
    assert.equal(s.insert('rolling', D(3), SRC()), false, code);
    assert.equal(s.delete('rolling'), false, code); // a delete is not reported done either
    assert.equal(s.writeJournal({ op: 'forget_reason', reason: 'too_early', at: NOW.toISOString() }), false, code);
    assert.equal(s.suppressType('daily'), false, code);
    state.code = null;
    assert.equal(s.delete('rolling'), true);
  }
});

test('a failed directory sync makes a whole forget fail, not succeed without durability', (t) => {
  const state = { code: null };
  const { s } = mk(t, U(1), { fsImpl: failing(state) });
  s.create('rolling', [D(1), D(2)], [SRC()]);
  state.code = 'EIO';
  assert.equal(s.delete('rolling'), false); // the file may be gone, but durability is not claimed
  state.code = null;
  assert.equal(s.delete('rolling'), true); // the retry syncs the directory before reporting done
  assert.equal(s.view('rolling'), null);
  state.code = 'EIO';
  assert.equal(s.delete('rolling'), false); // even though the file is already gone: not durable yet
  state.code = null;
  assert.equal(s.delete('rolling'), true);
});

test('the tolerated "not supported" codes do not fail anything; on windows the documented codes are tolerated too', (t) => {
  for (const [code, platform] of [
    ['ENOTSUP', 'linux'],
    ['EOPNOTSUPP', 'darwin'],
    ['EINVAL', 'win32'],
    ['EPERM', 'win32'],
    ['EISDIR', 'win32'],
  ]) {
    const state = { code };
    const { s } = mk(t, U(1), { fsImpl: failing(state), platform });
    assert.equal(create(s), true, `${code} ${platform}`);
    assert.equal(s.insert('rolling', D(3), SRC()), true);
    assert.equal(s.delete('rolling'), true);
    assert.equal(s.lastStatus, 'ok');
  }
  // the same codes are NOT tolerated where the platform does support directory sync
  const state = { code: 'EINVAL' };
  const root = tempRoot();
  t.after(() => cleanup(root));
  assert.throws(() => new MemoryStore(root, U(1), { fsImpl: failing(state), platform: 'linux' }), /EINVAL/); // even creating the folder is synced
});

// ---------- only ENOENT means absent: a file that exists but cannot be read is never overwritten ----------
test('a read error (EACCES, EIO) on an existing file fails create, insert, replaceFacts and delete and changes nothing', (t) => {
  for (const code of ['EACCES', 'EIO']) {
    const state = { on: false };
    const fsImpl = {
      ...fs,
      openSync: (/** @type {string} */ p, /** @type {[fs.OpenMode, fs.Mode?]} */ ...rest) => {
        if (state.on && String(p).endsWith('health/rolling.md')) throw Object.assign(new Error(`injected ${code}`), { code });
        return fs.openSync(p, ...rest);
      },
    };
    const { s } = mk(t, U(1), { fsImpl });
    assert.equal(create(s, 'rolling'), true);
    const file = path.join(s.dir, 'health/rolling.md');
    const before = fs.readFileSync(file);
    state.on = true;
    assert.throws(() => s.create('rolling', [D(5)], [SRC()]), MemoryUnavailableError, `create ${code}`); // it exists: not "absent"
    assert.throws(() => s.insert('rolling', D(3), SRC()), MemoryUnavailableError, `insert ${code}`);
    assert.throws(() => s.replaceFacts('rolling', [D(9)], [SRC()]), MemoryUnavailableError, `replaceFacts ${code}`);
    assert.throws(() => s.strReplace('rolling', D(1).text, D(1, 45)), MemoryUnavailableError, `strReplace ${code}`);
    assert.throws(() => s.delete('rolling'), MemoryUnavailableError, `delete ${code}`);
    state.on = false;
    assert.ok(fs.readFileSync(file).equals(before), `${code}: the file is byte-identical`);
    assert.deepEqual(leftovers(s), []);
    assert.deepEqual(s.view('rolling').split('\n').slice(3, 5), [
      '- [daily] 2026-10-01: Running 30 min',
      '- [daily] 2026-10-02: Running 30 min',
    ]);
    // a genuinely absent file is still created
    assert.equal(s.delete('rolling'), true);
    assert.equal(create(s, 'rolling'), true);
  }
});

test('the write path itself refuses to overwrite a file it cannot read (not only the callers that read first)', (t) => {
  const state = { on: false };
  const fsImpl = {
    ...fs,
    openSync: (/** @type {string} */ p, /** @type {[fs.OpenMode, fs.Mode?]} */ ...rest) => {
      if (state.on && String(p).endsWith('health/rolling.md')) throw Object.assign(new Error('injected EIO'), { code: 'EIO' });
      return fs.openSync(p, ...rest);
    },
  };
  const { s } = mk(t, U(1), { fsImpl });
  create(s, 'rolling');
  const before = fs.readFileSync(path.join(s.dir, 'health/rolling.md'));
  const doc = s.read('rolling');
  state.on = true;
  assert.throws(() => s.replaceFacts('rolling', doc.facts.slice(1), doc.sources), MemoryUnavailableError); // facts and sources already in hand
  assert.match(s.lastError, /cannot be read/);
  assert.ok(fs.readFileSync(path.join(s.dir, 'health/rolling.md')).equals(before));
  assert.deepEqual(leftovers(s), []);
});

// ---------- creating the root: every missing ancestor, one level at a time, each parent synced ----------
function recordingFs() {
  const log = [];
  const fdPath = new Map();
  const fsImpl = {
    ...fs,
    mkdirSync: (p, ...rest) => {
      log.push(`mkdir ${p}`);
      return fs.mkdirSync(p, ...rest);
    },
    openSync: (/** @type {string} */ p, /** @type {[fs.OpenMode, fs.Mode?]} */ ...rest) => {
      const fd = fs.openSync(p, ...rest);
      fdPath.set(fd, p);
      return fd;
    },
    fsyncSync: (fd) => {
      log.push(`fsync ${fdPath.get(fd)}`);
      return fs.fsyncSync(fd);
    },
  };
  return { fsImpl, log };
}

test('an absent root is created one level at a time and the parent of each new directory is synced', (t) => {
  const base = fs.realpathSync(tempRoot());
  t.after(() => cleanup(base));
  const root = path.join(base, 'a', 'b', 'c'); // none of a, b, c exists
  const { fsImpl, log } = recordingFs();
  const s = new MemoryStore(root, U(1), { fsImpl });
  assert.deepEqual(log, [
    `mkdir ${path.join(base, 'a')}`,
    `fsync ${base}`,
    `mkdir ${path.join(base, 'a', 'b')}`,
    `fsync ${path.join(base, 'a')}`,
    `mkdir ${root}`,
    `fsync ${path.join(base, 'a', 'b')}`,
    `mkdir ${s.dir}`,
    `fsync ${root}`, // the user folder, then its parent
  ]);
  // a root that already exists only needs the user folder synced; an existing user folder needs nothing
  const again = recordingFs();
  new MemoryStore(root, U(2), { fsImpl: again.fsImpl });
  assert.deepEqual(again.log, [`mkdir ${path.join(root, U(2))}`, `fsync ${root}`]);
  const third = recordingFs();
  new MemoryStore(root, U(2), { fsImpl: third.fsImpl });
  assert.deepEqual(third.log, []);
});

test('a failed sync of an ancestor fails the construction; the tolerated codes do not', (t) => {
  const base = fs.realpathSync(tempRoot());
  t.after(() => cleanup(base));
  const failOn = (code, after) => {
    const { fsImpl } = recordingFs();
    let n = 0;
    return {
      ...fsImpl,
      fsyncSync: (fd) => {
        if (++n >= after) throw Object.assign(new Error(code), { code });
        return fs.fsyncSync(fd);
      },
    };
  };
  // the sync of the topmost new directory's parent (the first one) fails
  assert.throws(() => new MemoryStore(path.join(base, 'x', 'y'), U(1), { fsImpl: failOn('EIO', 1), platform: 'linux' }), /EIO/);
  assert.throws(() => new MemoryStore(path.join(base, 'p', 'q'), U(1), { fsImpl: failOn('EACCES', 2), platform: 'linux' }), /EACCES/); // a middle one
  assert.ok(new MemoryStore(path.join(base, 'm', 'n'), U(1), { fsImpl: failOn('ENOTSUP', 1), platform: 'linux' }));
});
