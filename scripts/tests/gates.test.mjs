// The check scripts must be able to fail. Each case builds a small stand-in repository in a temporary folder, breaks one
// thing in it and expects ./verify.sh to say so. No network, no key, no simulator.
import assert from 'node:assert/strict';
import { execFileSync, spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { chmodSync, cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { after, test } from 'node:test';
import { fileURLToPath } from 'node:url';

const root = join(dirname(fileURLToPath(import.meta.url)), '../..');
const folders = [];
after(() => folders.forEach((folder) => rmSync(folder, { recursive: true, force: true })));

const evalOutput = `2 of 2 weeks hold every guard
timing
  BEFORE sessions 4, overTime 3
  AFTER sessions 4, overTime 0

items
  BEFORE underFour 2
  AFTER underFour 0
`;
const readme = `2 of 2 test weeks
| Runs past the time you have | 3 of 4 | 0 of 4 |
| Has fewer than four movements | 2 of 4 | 0 of 4 |
`;
const bundles = {
  'memory-agent/dist/memory-phone.js': ['app/Evergreen/Resources/Memory/memory-phone.js', 'docs/demo/engines/memory-phone.js'],
  'recommend-agent/dist/recommend-phone.js': ['app/Evergreen/Resources/Engines/recommend-phone.js', 'docs/demo/engines/recommend-phone.js'],
  'calendar-planner/dist/calendar-phone.js': ['app/Evergreen/Resources/Engines/calendar-phone.js', 'docs/demo/engines/calendar-phone.js'],
};
const passing = 'echo "# pass 3"';

/** A healthy stand-in: the real scripts, with packages that only say they passed. */
function repository() {
  const folder = mkdtempSync(join(tmpdir(), 'evergreen-gate-'));
  folders.push(folder);
  const put = (path, text) => {
    mkdirSync(dirname(join(folder, path)), { recursive: true });
    writeFileSync(join(folder, path), text);
  };
  const pack = (path, scripts) => put(`${path}package.json`, JSON.stringify({ name: 'x', private: true, scripts }));
  for (const file of ['verify.sh', 'scripts', '.githooks']) cpSync(join(root, file), join(folder, file), { recursive: true });
  rmSync(join(folder, 'scripts/tests'), { recursive: true });
  put('scripts/tests/ok.test.mjs', "import { test } from 'node:test';\ntest('ok', () => {});\n");
  put('scripts/verify-media.sh', '#!/bin/sh\n');
  chmodSync(join(folder, 'scripts/verify-media.sh'), 0o755);
  put('app/scripts/check-design-tokens.mjs', '');
  put('README.md', readme);
  put('eval.txt', evalOutput);
  pack('', { lint: 'true', 'format:check': 'true', types: 'true' });
  for (const name of ['memory-agent', 'recommend-agent', 'calendar-planner', 'contract']) {
    pack(`${name}/`, { test: passing, check: 'true', 'eval:home': 'cat ../eval.txt' });
    mkdirSync(join(folder, name, 'node_modules'), { recursive: true });
  }
  mkdirSync(join(folder, 'node_modules'));
  for (const [built, copies] of Object.entries(bundles)) for (const path of [built, ...copies]) put(path, built);
  put('.gitignore', 'node_modules\n');
  // No uv here: the live demo has its own test.
  for (const tool of ['node', 'npm', 'git']) put(`node_modules/.tools/${tool}`, `#!/bin/sh\nexec "${which(tool)}" "$@"\n`);
  execFileSync('chmod', ['-R', '+x', join(folder, 'node_modules/.tools')]);
  const git = (...words) =>
    execFileSync('git', ['-c', 'user.name=t', '-c', 'user.email=t@example.com', ...words], { cwd: folder, stdio: 'pipe' });
  git('init', '-q');
  git('add', '-A');
  git('commit', '-q', '-m', 'chore: start');
  return { folder, put, pack, git };
}

const which = (tool) => execFileSync('sh', ['-c', `command -v ${tool}`], { encoding: 'utf8' }).trim();

function verify(folder, ...options) {
  /** @type {Record<string, string | undefined>} */
  const env = { ...process.env, PATH: `${join(folder, 'node_modules/.tools')}:/usr/bin:/bin`, CI: '' };
  delete env.NODE_TEST_CONTEXT;
  const { status, stdout, stderr } = spawnSync('./verify.sh', options, { cwd: folder, env, encoding: 'utf8' });
  return { status, said: stdout + stderr };
}

function refuses(folder, words) {
  const { status, said } = verify(folder);
  assert.equal(status, 1, said);
  assert.match(said, words);
  assert.doesNotMatch(said, /ALL CHECKS PASSED/);
}

test('a healthy repository passes, and says that the app was not checked', () => {
  const { status, said } = verify(repository().folder);
  assert.equal(status, 0, said);
  assert.match(said, /Not checked:[\s\S]*the iPhone app/);
  assert.match(said, /ALL CHECKS PASSED \(\d+\)/);
});

test('a key in a file is found, and is not printed', () => {
  const { folder, put } = repository();
  const key = `AIza${'x'.repeat(35)}`;
  put('notes.txt', key);
  refuses(folder, /FAIL {2}no keys[\s\S]*notes\.txt: Google API key/);
  assert.ok(!verify(folder).said.includes(key));
});

test('a bundle that is not the current build is found', () => {
  const { folder, put } = repository();
  put('app/Evergreen/Resources/Memory/memory-phone.js', 'older');
  put('docs/demo/engines/calendar-phone.js', 'older');
  refuses(folder, /FAIL {2}copy dist over: app\/Evergreen\/Resources\/Memory\S+ docs\/demo\/engines\/calendar/);
});

test('a README number that no longer holds is found', () => {
  const { folder, put } = repository();
  put('README.md', readme.replace('3 of 4', '1 of 4'));
  refuses(folder, /README\.md lacks: \| Runs past/);
});

test('a test run that counted nothing does not pass', () => {
  const { folder, pack } = repository();
  pack('memory-agent/', { test: 'echo "# pass 0"' });
  refuses(folder, /FAIL {2}memory-agent: no passing test/);
});

test('a failing test, lint and a print left in the app each fail', () => {
  const { folder, put, pack, git } = repository();
  pack('contract/', { test: 'false', check: 'false' });
  pack('', { lint: 'false', 'format:check': 'false', types: 'false' });
  put('app/Evergreen/Left.swift', 'func f() { print("here") }\n');
  git('add', '-A');
  const { status, said } = verify(folder);
  assert.equal(status, 1);
  for (const words of [
    /FAIL {2}contract tests/,
    /FAIL {2}contract: the three bundles/,
    /FAIL {2}lint/,
    /FAIL {2}format/,
    /FAIL {2}types/,
    /FAIL {2}print or NSLog/,
  ])
    assert.match(said, words);
});

test('an unknown option stops at once', () => {
  const { status, said } = verify(repository().folder, '--ap');
  assert.equal(status, 2);
  assert.match(said, /Unknown option: --ap/);
});

test('a fix commits only what verify.sh passed on, with a message in the agreed form', () => {
  const { folder, put, git } = repository();
  git('config', 'core.hooksPath', '.githooks');
  put('a.txt', 'one\n');
  assert.equal(verify(folder).status, 0);
  put('a.txt', 'two\n');
  git('add', '-A');
  const fix = ['commit', '-q', '-m', 'fix(app): a', '-m', 'Bug-Case: 1'];
  assert.throws(() => git(...fix), /changed after/);
  put('a.txt', 'one\n');
  git('add', '-A');
  assert.throws(() => git('commit', '-q', '-m', 'Fixed a thing'), /type\(scope\)/);
  assert.throws(() => git('commit', '-q', '-m', 'fix(app): a'), /Bug-Case/);
  git(...fix);
});

test('the real-model script stops without a key or a simulator, before anything runs', () => {
  const script = join(root, 'app/scripts/eval-real-ai.sh');
  const run = (extra) => spawnSync('sh', [script], { env: { PATH: process.env.PATH, HOME: '/nowhere', ...extra }, encoding: 'utf8' });
  const without = run({});
  assert.equal(without.status, 2);
  assert.match(without.stderr, /No GEMINI_API_KEY/);
  const noSimulator = run({ GEMINI_API_KEY: 'NOT-A-REAL-KEY' });
  assert.equal(noSimulator.status, 2);
  assert.match(noSimulator.stderr, /simulator/);
  assert.ok(!(noSimulator.stdout + noSimulator.stderr).includes('NOT-A-REAL-KEY'));
});

test('every Python tool verify.sh runs is locked to exact versions with fingerprints', () => {
  const script = readFileSync(join(root, 'verify.sh'), 'utf8');
  assert.doesNotMatch(script, /uvx|uv tool run/);
  const run = [...script.matchAll(/\buv run (\S+) (\S+\.py)/g)];
  assert.ok(run.length >= 2);
  for (const [, option, file] of run) {
    assert.equal(option, '--locked');
    assert.match(readFileSync(join(root, `${file}.lock`), 'utf8'), /hash = "sha256:/);
  }
});

test('a film too big for GitHub to show is refused', () => {
  const { folder, put } = repository();
  cpSync(join(root, 'scripts/verify-media.sh'), join(folder, 'scripts/verify-media.sh'));
  const look = (path, bytes) => {
    const film = Buffer.alloc(bytes);
    put(path, film);
    put('scripts/media.sha256', `${createHash('sha256').update(film).digest('hex')}  ${path}\n`);
    return spawnSync('scripts/verify-media.sh', ['--quick'], { cwd: folder, encoding: 'utf8' });
  };
  for (const path of ['docs/demo.mp4', 'docs/films/film.mp4']) {
    assert.equal(look(path, 9_999_999).status, 0);
    const big = look(path, 10_000_000);
    assert.equal(big.status, 1);
    assert.match(big.stdout, /10 MB or more/);
    look(path, 1);
  }
});

test('a built app with debug code, or with a key in it, is refused', () => {
  const { folder, put } = repository();
  const look = () => spawnSync('scripts/check-app-bundle.sh', ['Evergreen.app'], { cwd: folder, encoding: 'utf8' });
  assert.equal(look().status, 1);
  put('Evergreen.app/Evergreen', 'release');
  assert.equal(look().status, 0);
  put('Evergreen.app/Evergreen', 'release -uiFakePermissions');
  assert.match(look().stdout, /debug code/);
  put('Evergreen.app/Evergreen', 'release');
  put('Evergreen.app/settings.plist', `AIza${'x'.repeat(35)}`);
  assert.match(look().stdout, /settings\.plist: Google API key/);
});

test('the real-model script fails when a section has no summary or the key is refused', () => {
  const { folder, put } = repository();
  cpSync(join(root, 'app/scripts/eval-real-ai.sh'), join(folder, 'app/scripts/eval-real-ai.sh'));
  const run = (output) => {
    put('node_modules/.tools/xcodebuild', `#!/bin/sh\nprintf '%s\\n' ${output.map((line) => `'${line}'`).join(' ')}\n`);
    chmodSync(join(folder, 'node_modules/.tools/xcodebuild'), 0o755);
    const env = {
      PATH: `${join(folder, 'node_modules/.tools')}:/usr/bin:/bin`,
      HOME: '/nowhere',
      GEMINI_API_KEY: 'NOT-A-REAL-KEY',
      EVAL_SECTION: 'safety',
    };
    return spawnSync('sh', [join(folder, 'app/scripts/eval-real-ai.sh'), 'an id'], { env, encoding: 'utf8' });
  };
  assert.equal(run(['EVAL safety SUMMARY 3 of 3', '** TEST SUCCEEDED **']).status, 0);
  const cutShort = run(['** TEST SUCCEEDED **']);
  assert.equal(cutShort.status, 1);
  assert.match(cutShort.stderr, /No summary for safety/);
  assert.equal(run(['EVAL safety SUMMARY 1 of 3', '** TEST FAILED **']).status, 1);
  assert.match(run(['EVAL STOPPED']).stderr, /refused/);
});
