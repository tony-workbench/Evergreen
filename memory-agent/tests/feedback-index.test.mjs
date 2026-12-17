// The planner's index of the memory files, and the one canonical order they are written in.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  MemoryUnavailableError,
  FILE_KINDS,
  changePreference,
  memoryIndex,
  factLines,
  F,
  REASONS,
  S,
  FEEDBACK_FILE,
  PREFS_FILE,
  HISTORY_FILE,
} from '../src/store/index.mjs';
import { NOW, seedProfile, cov, ROLL_SRC, R, U } from './store-helpers.mjs';
import { mk, tap, assertIndexLines, acc, all, changeAt } from './helpers/feedback.mjs';

test('memoryIndex: pinned in full first, others as a count line, nothing else', (t) => {
  const s = mk(t);
  seedProfile(s);
  tap(s, R(1), 'too_long');
  tap(s, R(2), 'too_long');
  changePreference(s, { reason: 'too_long', why: 'goal_change', now: NOW });
  const p = memoryIndex(s);
  assert.ok(p.includes('## about-user/profile.md (2 facts)'));
  assert.ok(p.includes('## preferences/workouts.md (1 facts)'));
  assert.ok(!p.includes('feedback/recommendations.md')); // feedback was moved to history, file is gone
  assert.ok(p.includes('- history/preferences.md: 1 facts'));
  assert.ok(p.includes('## Other memory files (1 files)'));
  assert.ok(p.indexOf('## preferences/workouts.md') < p.indexOf('Other memory files'));
  assert.ok(p.lastIndexOf('## ') < p.indexOf('- history/'));
  assert.ok(!p.includes('replaced because')); // history is a count line only
});

test('memoryIndex lists feedback as a cold file with a count generated from the file', (t) => {
  const s = mk(t);
  seedProfile(s);
  for (let i = 1; i <= 4; i++) tap(s, R(i), i % 2 ? 'too_long' : 'too_late');
  const p = memoryIndex(s);
  assert.ok(p.includes('- feedback/recommendations.md: 4 facts'));
  assert.ok(!p.includes('What the user said'));
  assert.ok(p.split(/\s+/).length < 600, `words: ${p.split(/\s+/).length}`);
});

test('pinned profile and preferences are printed in full; rolling is the compact view', (t) => {
  const s = mk(t);
  seedProfile(s);
  Object.keys(REASONS).forEach((reason, i) => {
    tap(s, R(10 + i), reason);
    tap(s, R(50 + i), reason);
  });
  const prefs = s.read(PREFS_FILE).facts;
  assert.equal(prefs.length, 5);
  const p = memoryIndex(s);
  for (const f of [...prefs, ...s.read('profile').facts]) assert.ok(p.includes(`- ${f.text}`), f.text); // nothing cut
  assert.ok(p.includes('## preferences/workouts.md (5 facts)'));
});

test('the compact rolling view: all weekly lines, the latest 7 daily lines, a count of the earlier ones; under 600 words', (t) => {
  const s = mk(t);
  seedProfile(s); // 28 daily + 12 weekly in the rolling file
  tap(s, R(1));
  tap(s, R(2));
  acc(s, R(3));
  const p = memoryIndex(s);
  assertIndexLines(s);
  const lines = p.split('\n');
  const daily = lines.filter((l) => l.startsWith('- [daily]'));
  assert.deepEqual(
    daily.map((l) => l.slice(10, 20)),
    ['2026-10-22', '2026-10-23', '2026-10-24', '2026-10-25', '2026-10-26', '2026-10-27', '2026-10-28'],
  ); // the latest 7
  assert.equal(lines.filter((l) => l.startsWith('- [weekly]')).length, 12); // all weekly lines
  assert.ok(lines.includes('- health/rolling.md: 21 earlier daily lines not shown'));
  assert.ok(lines.includes('## health/rolling.md (40 facts)'));
  const words = p.split(/\s+/).filter(Boolean).length;
  assert.ok(words < 600, `words: ${words}`);
  // no earlier day leaks into the text
  assert.ok(!p.includes('[daily] 2026-10-21') && !p.includes('[daily] 2026-10-01'));
  // with 7 or fewer daily lines there is no note
  const u = mk(t, U(2));
  u.create('rolling', [F.daily({ date: '2026-10-01', items: [{ activity: 'Running', minutes: 30 }] })], [ROLL_SRC()]);
  assert.ok(!memoryIndex(u).includes('not shown'));
});

test('memoryIndex is deterministic and independent of creation order', (t) => {
  const a = mk(t, U(1));
  const b = mk(t, U(2));
  seedProfile(a);
  tap(a, R(1));
  tap(a, R(2));
  tap(b, R(1));
  tap(b, R(2));
  seedProfile(b);
  assert.equal(memoryIndex(a), memoryIndex(a));
  assert.equal(memoryIndex(a), memoryIndex(b));
});

test('memoryIndex of an empty store is empty and never lists sources', (t) => {
  const s = mk(t);
  assert.equal(memoryIndex(s), '');
  seedProfile(s);
  assert.ok(!memoryIndex(s).includes('[S-roll]'));
});

test('index never lists stray files or caller-chosen paths', (t) => {
  const s = mk(t);
  seedProfile(s);
  fs.writeFileSync(path.join(s.dir, 'heart_rate_180.md'), 'x');
  fs.mkdirSync(path.join(s.dir, 'notes'));
  fs.writeFileSync(path.join(s.dir, 'notes', 'raw_samples.md'), 'x');
  const p = assertIndexLines(s);
  assert.ok(!/heart_rate|raw_samples|notes/.test(p));
});

test('a hand-edited pinned file with an invalid line is never returned or indexed', (t) => {
  const s = mk(t);
  seedProfile(s);
  const FILES = { profile: 'about-user/profile.md', rolling: 'health/rolling.md' };
  const good = Object.fromEntries(Object.entries(FILES).map(([k, rel]) => [k, fs.readFileSync(path.join(s.dir, rel), 'utf8')]));
  const bad = [
    ['profile', '- Heart rate 180 bpm'], // no template
    ['rolling', '- Heart rate 180 bpm'],
    ['rolling', '- Workouts logged on 99 of the 28 days ending 2026-11-17'], // grammar fits, numbers do not
    ['rolling', '- Workouts logged on 03 of the 28 days ending 2026-11-17'], // not the canonical rendering
    ['rolling', '- Workouts logged on 5 of the 28 days ending 2026-02-30'], // not a date
    ['rolling', '- Workouts logged on 5 of 28 days'], // the older wording, no end date
    ['rolling', '- Days of data: 1000 (ending 2026-11-17)'],
    ['rolling', '- Days of data: 9'],
    ['rolling', '- Thin history: 9 days of data ending 2026-11-17'], // the old, judging wording is gone
    ['profile', '- 4-week average: 1.250 workouts per week (as of 2026-11-18, valid until 2026-11-19)'],
    ['profile', '- [daily] 2026-10-01: Running 40 min'], // a rolling fact in the profile file
    ['profile', '- Workouts logged on 5 of the 28 days ending 2026-11-17'], // a coverage fact in the profile file
  ];
  for (const [kind, line] of bad) {
    const f = path.join(s.dir, FILES[kind]);
    fs.writeFileSync(f, good[kind].replace('## Sources', `${line}\n## Sources`));
    assert.throws(() => s.view(kind), MemoryUnavailableError, line);
    assert.throws(() => s.viewPath(FILES[kind]), MemoryUnavailableError, line);
    assert.throws(() => s.read(kind), MemoryUnavailableError, line);
    assert.throws(() => memoryIndex(s), MemoryUnavailableError, line);
    assert.throws(
      () => s.insert(kind, kind === 'rolling' ? cov(5, 7) : F.thin({ days: 3, endDate: '2026-11-17' }), ROLL_SRC()),
      MemoryUnavailableError,
      line,
    );
    fs.writeFileSync(f, good[kind]);
  }
  const rf = path.join(s.dir, FILES.rolling);
  const dup = '- Workouts logged on 1 of the 28 days ending 2026-11-17';
  fs.writeFileSync(rf, good.rolling.replace('## Sources', `${dup}\n${dup}\n## Sources`));
  assert.throws(() => memoryIndex(s), MemoryUnavailableError); // duplicate
  fs.writeFileSync(rf, good.rolling.replace('- [S-roll]', '- Heart rate 180 bpm\n- [S-roll]'));
  assert.throws(() => memoryIndex(s), MemoryUnavailableError); // bad source line
  fs.writeFileSync(rf, good.rolling.replace('# Rolling summaries', '# Rolling 180 bpm'));
  assert.throws(() => memoryIndex(s), MemoryUnavailableError); // bad title
  assert.equal(s.delete('rolling'), true); // an invalid file can still be cleared
  fs.writeFileSync(rf, good.rolling);
  assert.ok(memoryIndex(s).includes('4-week average'));
});

test('a feedback file with a fact that no constructor would write is refused', (t) => {
  const s = mk(t);
  tap(s, R(1));
  const f = path.join(s.dir, 'feedback/recommendations.md');
  const good = fs.readFileSync(f, 'utf8');
  fs.writeFileSync(
    f,
    good.replace('## Sources', `- Declined 1 run suggested for Wed 07:00 as too early (recommendation ${R(1)})\n## Sources`),
  );
  assert.throws(() => s.view(FEEDBACK_FILE), MemoryUnavailableError); // duplicate
  fs.writeFileSync(
    f,
    good.replace('## Sources', `- Declined 1 run suggested for Wed 08:00 as too late (recommendation ${R(1)})\n## Sources`),
  );
  assert.throws(() => s.view(FEEDBACK_FILE), MemoryUnavailableError); // same id twice
  assert.throws(() => tap(s, R(2)), MemoryUnavailableError);
});

// ---------- one canonical order: the same facts give the same bytes and the same planner text ----------
const permutations = (xs) => {
  const rot = (k) => [...xs.slice(k), ...xs.slice(0, k)];
  const half = Math.floor(xs.length / 2);
  return [
    xs,
    [...xs].reverse(),
    rot(1),
    rot(2),
    rot(xs.length - 1),
    [...xs.slice(half)].reverse().concat(xs.slice(0, half)),
    xs.filter((_, i) => i % 2).concat(xs.filter((_, i) => !(i % 2))),
  ];
};

const rollingInput = () => {
  const day = (d, m) => F.daily({ date: `2026-10-${String(d).padStart(2, '0')}`, items: [{ activity: 'Running', minutes: m }] });
  const wk = (w, c) => F.weekly({ weekStart: w, count: c, minutes: c * 40 });
  return {
    facts: [
      day(9, 30),
      day(2, 40),
      day(11, 20),
      wk('2026-09-28', 3),
      wk('2026-09-14', 2),
      wk('2026-10-05', 4),
      cov(5, 28),
      cov(2, 7),
      cov(30, 84),
      F.thin({ days: 9, endDate: '2026-11-17' }),
    ],
    sources: ['2026-11-18T12:00:00.000Z', '2026-11-16T12:00:00.000Z', '2026-11-17T12:00:00.000Z'].map((at) =>
      S.roll({ date: at.slice(0, 10), at: new Date(at) }),
    ),
  };
};

test('rolling and profile are written in one canonical order, whatever order the facts and sources come in', (t) => {
  const prof = F.profile({ perWeek: 3, asOf: '2026-11-18', validUntil: '2026-11-19' });
  const mix = F.mix({ items: [{ activity: 'Running', count: 6 }], asOf: '2026-11-18' });
  const { facts, sources } = rollingInput();
  const expectedRolling = [
    '[daily] 2026-10-02: Running 40 min',
    '[daily] 2026-10-09: Running 30 min',
    '[daily] 2026-10-11: Running 20 min',
    '[weekly] Week of 2026-09-14: 2 workouts, 80 min',
    '[weekly] Week of 2026-09-28: 3 workouts, 120 min',
    '[weekly] Week of 2026-10-05: 4 workouts, 160 min',
    'Workouts logged on 5 of the 28 days ending 2026-11-17',
    'Workouts logged on 2 of the 7 days ending 2026-11-17',
    'Workouts logged on 30 of the 84 days ending 2026-11-17',
    'Days of data: 9 (ending 2026-11-17)',
  ];
  const files = { rolling: new Set(), profile: new Set(), indexes: new Set(), inserted: new Set() };
  permutations(facts).forEach((fp, i) => {
    const sp = permutations(sources)[i];
    const s = mk(t, U(1));
    assert.equal(s.create('rolling', fp, sp), true);
    assert.equal(s.create('profile', i % 2 ? [prof, mix] : [mix, prof], sp), true);
    files.rolling.add(s.view('rolling'));
    files.profile.add(s.view('profile'));
    files.indexes.add(memoryIndex(s));
    assert.deepEqual(
      factLines(s.view('rolling')).map((l) => l.slice(2)),
      expectedRolling,
    );
    // the same facts added one at a time, in that order, give the same file
    const u = mk(t, U(2));
    assert.equal(u.create('rolling', [fp[0]], [sp[0]]), true);
    fp.slice(1).forEach((f, j) => assert.equal(u.insert('rolling', f, sp[(j + 1) % sp.length]), true));
    files.inserted.add(u.view('rolling'));
  });
  assert.equal(files.rolling.size, 1, 'rolling differs between orders');
  assert.equal(files.profile.size, 1, 'profile differs between orders');
  assert.equal(files.indexes.size, 1, 'memoryIndex differs between orders');
  assert.equal(files.inserted.size, 1, 'insert order changes the file');
  assert.deepEqual(
    factLines([...files.profile][0])
      .map((l) => l.slice(2))
      .map((x) => x.split(':')[0]),
    ['Last 4 weeks by type', '4-week average'],
  ); // by type id: mix, profile
  // sources: no fact owns an S-roll source, so they follow the facts, by text
  const rollSources = [...files.rolling][0].split('## Sources\n')[1].split('\n').filter(Boolean);
  assert.deepEqual(rollSources, [...rollSources].sort());
});

test('feedback, preferences and history are canonical too: sources follow their facts', (t) => {
  const make = (order) => {
    const s = mk(t, U(1));
    for (const [id, reason, h] of order) tap(s, R(id), reason, { hour: h, now: new Date(`2026-11-1${id}T09:00:00Z`) });
    acc(s, R(9));
    return s;
  };
  const input = [
    [1, 'too_early', 7],
    [2, 'too_early', 8],
    [3, 'too_long', 9],
    [4, 'too_long', 10],
    [5, 'too_late', 11],
  ];
  const bytes = new Set();
  const indexes = new Set();
  for (const order of permutations(input)) {
    const s = make(order);
    bytes.add(['feedback', 'preferences'].map((k) => s.view(k)).join('\n--\n'));
    indexes.add(memoryIndex(s));
  }
  assert.equal(bytes.size, 1);
  assert.equal(indexes.size, 1);
  const fb = [...bytes][0].split('\n--\n')[0];
  const sourceIds = fb
    .split('## Sources\n')[1]
    .split('\n')
    .filter(Boolean)
    .map((l) => /\[S(rec_\d+)\]/.exec(l)[1]);
  const factIds = factLines(fb).map((l) => /\((?:recommendation) (rec_\d+)\)/.exec(l)[1]);
  assert.deepEqual(sourceIds, factIds); // sources in the order of their facts
  // a hand-reordered file prints in the same order as the canonical one
  const s = make(input);
  const printed = memoryIndex(s);
  const f = path.join(s.dir, 'preferences/workouts.md');
  const text = fs.readFileSync(f, 'utf8');
  const [head, rest] = text.split('## Current facts\n');
  const [facts, srcs] = rest.split('## Sources\n');
  fs.writeFileSync(
    f,
    `${head}## Current facts\n${facts.split('\n').filter(Boolean).reverse().join('\n')}\n## Sources\n${srcs.split('\n').filter(Boolean).reverse().join('\n')}\n`,
  );
  assert.equal(memoryIndex(s), printed);
});

test('the history file label is neutral: it names the file and asserts nothing about the preferences', (t) => {
  assert.equal(FILE_KINDS.history.summary, 'Preference history');
  for (const k of Object.values(FILE_KINDS)) assert.ok(!/\b(true|false|no longer|were|are)\b/i.test(k.summary), k.summary);
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  changeAt(s);
  assert.ok(s.view(HISTORY_FILE).startsWith('<!-- idx: tier=cold; summary=Preference history -->\n# Preference history\n'));
  assert.ok(!all(s).includes('no longer are'));
});
