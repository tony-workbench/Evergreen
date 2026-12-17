// Derived facts: only the store writes them, and a forgotten type, key or day stays out.
/** @import { MemoryStore } from '../src/types.mjs' */
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  MemoryUnavailableError,
  FILE_KINDS,
  DERIVED_FACT_TYPES,
  changePreference,
  forget,
  forgetDerived,
  forgetFactType,
  forgetFactKey,
  restoreFactType,
  restoreFactKey,
  suppressedTypes,
  memoryIndex,
  factLines,
  F,
  reconstructFact,
  S,
  TEMP_SUFFIX,
  validateDocument,
  FEEDBACK_FILE,
  PREFS_FILE,
  HISTORY_FILE,
} from '../src/store/index.mjs';
import { DERIVE } from '../src/store/memory-store.mjs';
import { NOW, seedProfile, cov, ROLL_SRC, R, U, recording } from './store-helpers.mjs';
import { mk, tap, all, snapshot, later, flaky, assertLintedAndSourced } from './helpers/feedback.mjs';
import { wrong } from './helpers/wrong.mjs';

test('replaceFacts takes only trusted objects and rejects the whole call if one fails', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  const before = all(s);
  const doc = s.read(PREFS_FILE);
  const ok = doc.facts[0];
  assert.equal(s.replaceFacts(PREFS_FILE, [ok, wrong('Declined 9 suggestions as too early (Wed 07:00)')], doc.sources), false);
  assert.equal(s.replaceFacts(PREFS_FILE, [ok, wrong({ cls: 'fact', kind: 'standing', text: ok.text })], doc.sources), false);
  assert.equal(s.replaceFacts(PREFS_FILE, [ok], [wrong('[P-too_early] type=feedback')]), false);
  assert.equal(s.replaceFacts(PREFS_FILE, [cov(1)], doc.sources), false); // a coverage fact does not belong here
  assert.equal(all(s), before);
});

// ---------- derived facts: the store writes them, callers cannot ----------
const DERIVED = () => ({
  standing: F.standing({
    reason: 'too_early',
    count: 2,
    slots: [
      { weekday: 3, hour: 7 },
      { weekday: 3, hour: 7 },
    ],
  }),
  change: F.change({ reason: 'too_early', at: '2026-11-18T12:00:00.000Z', count: 2 }),
  history: F.history({ reason: 'too_early', count: 2, at: '2026-11-18T12:00:00.000Z', why: 'other' }),
});

test('callers cannot write standing, change or history facts, also after the preference was forgotten', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3), 'too_long');
  changePreference(s, { reason: 'too_early', why: 'other', now: NOW });
  assert.equal(
    forget(s, PREFS_FILE, 'At the change on 2026-11-18T12:00:00.000Z: 2 declines as too early moved to history; new count starts at 0'),
    true,
  );
  assert.equal(s.view(PREFS_FILE), null);
  assert.equal(s.view(HISTORY_FILE), null);
  const before = snapshot(s);
  const src = S.standing({ reason: 'too_early', at: NOW });
  for (const [type, fact] of Object.entries(DERIVED())) {
    for (const kind of Object.keys(FILE_KINDS)) {
      const source =
        type === 'history'
          ? S.history({ reason: 'too_early', changedAt: '2026-11-18T12:00:00.000Z', why: 'other', ids: [R(1), R(2)], at: NOW })
          : type === 'change'
            ? S.change({ reason: 'too_early', at: NOW })
            : src;
      assert.equal(s.create(kind, [fact], [source]), false, `create ${type} in ${kind}`);
      assert.equal(s.replaceFacts(kind, [fact], [source]), false, `replaceFacts ${type} in ${kind}`);
    }
    assert.match(s.lastError, /derived by the store/);
  }
  // also into an existing file, by insert and strReplace
  const taps = s.read(FEEDBACK_FILE);
  assert.equal(s.insert(PREFS_FILE, DERIVED().standing, src), false); // no preferences file: nothing to insert into
  tap(s, R(4));
  tap(s, R(5)); // the store itself makes a standing entry from new taps
  assert.equal(s.insert(PREFS_FILE, DERIVED().change, S.change({ reason: 'too_early', at: NOW })), false);
  const stand = s.read(PREFS_FILE).facts[0];
  assert.equal(s.strReplace(PREFS_FILE, stand.text, DERIVED().change, S.change({ reason: 'too_early', at: NOW })), false);
  assert.equal(s.replaceFacts(PREFS_FILE, [stand, DERIVED().change], s.read(PREFS_FILE).sources), false);
  assert.equal(s.read(FEEDBACK_FILE).facts.length, taps.facts.length + 2);
  assert.deepEqual(factLines(s.view(PREFS_FILE)), [`- Declined 2 suggestions as too early (Wed 07:00; Wed 07:00)`]);
  assert.notDeepEqual(snapshot(s), before); // the store's own recompute did write
});

test('a standing entry that disagrees with the taps held is refused on read, and a history entry needs its change fact', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  const f = path.join(s.dir, 'preferences/workouts.md');
  const good = fs.readFileSync(f, 'utf8');
  assert.ok(s.view(PREFS_FILE));
  const wrong = [
    good.replace('Declined 2 suggestions', 'Declined 3 suggestions').replace('(Wed 07:00; Wed 07:00)', '(Wed 07:00; Wed 07:00; Wed 07:00)'), // count above the taps
    good.replace('Wed 07:00; Wed 07:00', 'Wed 07:00; Fri 07:00'), // slots not from the taps
    good.replace('too early', 'too late'), // no such taps
  ];
  for (const text of wrong) {
    assert.equal(validateDocument(text, 'preferences'), null); // the template alone would accept it
    fs.writeFileSync(f, text);
    assert.throws(() => s.view(PREFS_FILE), MemoryUnavailableError, text);
    assert.throws(() => s.read(PREFS_FILE), MemoryUnavailableError);
    assert.throws(() => s.viewPath('preferences/workouts.md'), MemoryUnavailableError);
    assert.ok(memoryIndex(s).includes('Declined 2 suggestions as too early (Wed 07:00; Wed 07:00)')); // the recompute repairs it
    assert.equal(s.view(PREFS_FILE), good);
  }
  fs.writeFileSync(f, good.replace('## Sources', '## Sources').replace(/^- Declined.*\n/m, '')); // a standing entry that is missing
  assert.throws(() => s.view(PREFS_FILE), MemoryUnavailableError);
  assert.ok(memoryIndex(s));
  // a standing entry with no taps at all
  fs.rmSync(path.join(s.dir, 'feedback/recommendations.md'));
  assert.throws(() => s.view(PREFS_FILE), MemoryUnavailableError);
});

test('a history entry without its change fact is refused on read', (t) => {
  const s = mk(t);
  assert.equal(
    s[DERIVE](() =>
      s.create(
        HISTORY_FILE,
        [DERIVED().history],
        [S.history({ reason: 'too_early', changedAt: '2026-11-18T12:00:00.000Z', why: 'other', ids: [R(1), R(2)], at: NOW })],
      ),
    ),
    true,
  );
  assert.throws(() => s.view(HISTORY_FILE), MemoryUnavailableError);
  assert.throws(() => s.read(HISTORY_FILE), MemoryUnavailableError);
  // with the matching change fact it reads fine
  assert.equal(
    s[DERIVE](() => s.create(PREFS_FILE, [DERIVED().change], [S.change({ reason: 'too_early', at: NOW })])),
    true,
  );
  assert.ok(s.view(HISTORY_FILE));
  // a change fact for another date does not match
  s[DERIVE](() =>
    s.replaceFacts(
      PREFS_FILE,
      [F.change({ reason: 'too_early', at: '2026-11-19T12:00:00.000Z', count: 2 })],
      [S.change({ reason: 'too_early', at: NOW })],
    ),
  );
  assert.throws(() => s.view(HISTORY_FILE), MemoryUnavailableError);
});

test('stored sentences make no continuous-truth claim and stay true after later declines', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3), 'too_long');
  changePreference(s, { reason: 'too_early', why: 'schedule_change', now: NOW });
  const change = factLines(s.view(PREFS_FILE))[0];
  const hist = factLines(s.view(HISTORY_FILE))[0];
  assert.equal(change, '- At the change on 2026-11-18T12:00:00.000Z: 2 declines as too early moved to history; new count starts at 0');
  assert.equal(hist, '- Recorded 2 declines as too early; changed on 2026-11-18T12:00:00.000Z (reason given: schedule change)');
  // a later decline of the same kind does not make either stored sentence false: they are unchanged
  assert.equal(tap(s, R(14), 'too_early', later).written, true);
  assert.equal(tap(s, R(15), 'too_early', later).written, true);
  assert.equal(tap(s, R(16), 'too_early', later).written, true); // really recorded, three more declines
  assert.ok(
    factLines(s.view(PREFS_FILE)).some((l) => l.startsWith('- Declined 3 suggestions as too early since 2026-11-18T12:00:00.000Z')),
  );
  assert.ok(factLines(s.view(PREFS_FILE)).includes(change));
  assert.deepEqual(factLines(s.view(HISTORY_FILE)), [hist]);
  // no word in any stored fact claims the thing is still or until true
  for (const p of s.paths()) {
    for (const l of factLines(s.viewPath(p))) assert.ok(!/\b(until|now|currently|still|always|never)\b/i.test(l), l);
  }
  for (const f of Object.values(DERIVED())) assert.ok(!/\b(until|now|currently|still|always)\b/i.test(f.text), f.text);
});

// ---------- forgetting a fact type or one key of it ----------
const dayFact = (d, m = 40) => F.daily({ date: `2026-10-${String(d).padStart(2, '0')}`, items: [{ activity: 'Running', minutes: m }] });

const rollingTexts = (s) => (s.view('rolling') ? factLines(s.view('rolling')).map((l) => l.slice(2)) : []);

/**
 * A recompute the way the roll and the engine would do it from 28 logged days (2026-10-01 to 2026-10-28, 40 minutes each):
 * it skips suppressed types and keys, and treats forgotten days as unlogged, so no line depends on a forgotten day.
 */
const LOGGED = Array.from({ length: 28 }, (_, i) => `2026-10-${String(i + 1).padStart(2, '0')}`);

function recompute(s) {
  const sup = suppressedTypes(s);
  const days = LOGGED.filter((d) => !sup.days.includes(d));
  const facts = days.map((d) => dayFact(Number(d.slice(8))));
  const weeks = new Map();
  for (const d of days) {
    const t = Date.parse(`${d}T00:00:00Z`);
    const start = new Date(t - ((new Date(t).getUTCDay() + 6) % 7) * 86400000).toISOString().slice(0, 10);
    weeks.set(start, (weeks.get(start) ?? 0) + 1);
  }
  const within = (lo, hi) => sup.days.filter((d) => d >= lo && d <= hi);
  const plus = (d, n) => new Date(Date.parse(`${d}T00:00:00Z`) + n * 86400000).toISOString().slice(0, 10);
  for (const [start, n] of weeks)
    facts.push(F.weekly({ weekStart: start, count: n, minutes: 40 * n, excludedDays: within(start, plus(start, 6)) }));
  facts.push(
    F.coverage({
      workoutDays: days.filter((d) => d >= '2026-10-21').length,
      windowDays: 28,
      endDate: '2026-11-17',
      excludedDays: within('2026-10-21', '2026-11-17'),
    }),
    F.thin({ days: 9, endDate: '2026-11-17', excludedDays: within('0000-01-01', '2026-11-17') }),
  );
  const keep = (f) => !sup.types.includes(f.kind) && !sup.keys.some((k) => k.type === f.kind && f.key === `${f.kind}:${k.key}`);
  const out = facts.filter(keep);
  return out.length ? s.replaceFacts('rolling', out, [ROLL_SRC()]) : true;
}

const forgottenRaw = (s) => JSON.parse(fs.readFileSync(path.join(s.dir, 'forgotten.json'), 'utf8'));

test('forgetFactType: every line of the type goes, the recompute cannot write it again, other types stay', (t) => {
  const s = mk(t);
  seedProfile(s);
  recompute(s);
  assert.ok(rollingTexts(s).some((x) => x.startsWith('[daily]')));
  assert.equal(forgetFactType(s, 'daily'), true);
  assert.ok(!rollingTexts(s).some((x) => x.startsWith('[daily]')));
  assert.ok(rollingTexts(s).some((x) => x.startsWith('[weekly]')));
  assert.ok(s.view('profile').includes('4-week average'));
  assert.ok(!memoryIndex(s).includes('[daily]'));
  assert.deepEqual(forgottenRaw(s), ['type:daily']); // a type id, never content
  assert.deepEqual(suppressedTypes(s), { types: ['daily'], keys: [], days: [] });
  // the recompute (which skips suppressed types) never brings it back, however often it runs
  for (let i = 0; i < 3; i++) {
    assert.equal(recompute(s), true);
    assert.ok(!rollingTexts(s).some((x) => x.startsWith('[daily]')));
  }
  assert.ok(rollingTexts(s).some((x) => x.startsWith('[weekly]')));
  // restore: the type may be written again
  assert.equal(restoreFactType(s, 'daily'), true);
  assert.deepEqual(suppressedTypes(s), { types: [], keys: [], days: [] });
  assert.equal(recompute(s), true);
  assert.ok(rollingTexts(s).filter((x) => x.startsWith('[daily]')).length === 28);
  assert.equal(restoreFactType(s, 'daily'), true); // twice is harmless
});

test('forgetFactType also covers the profile file and the types without constructors yet', (t) => {
  const s = mk(t);
  seedProfile(s);
  assert.equal(forgetFactType(s, 'mix'), true);
  assert.ok(!s.view('profile').includes('Last 4 weeks by type'));
  assert.ok(s.view('profile').includes('4-week average'));
  assert.equal(forgetFactType(s, 'profile'), true);
  assert.equal(s.view('profile'), null); // nothing left: the file is gone
  assert.equal(forgetFactType(s, 'body'), true); // no constructor yet, still suppressible
  assert.deepEqual(suppressedTypes(s).types, ['body', 'mix', 'profile']);
  for (const id of ['today', 'week', 'load', 'regularity']) assert.ok(Object.hasOwn(DERIVED_FACT_TYPES, id), id);
  for (const bad of ['bogus', '', 'Daily', 'daily ', 'type:daily', '__proto__', 'toString', undefined, 5, null]) {
    assert.equal(forgetFactType(s, wrong(bad)), false, String(bad));
    assert.equal(restoreFactType(s, wrong(bad)), false, String(bad));
  }
  assert.deepEqual(suppressedTypes(s).types, ['body', 'mix', 'profile']);
});

test('forgetFactKey on a daily key forgets the DAY: the daily line and every aggregate covering it go, and the roll treats it as unlogged', (t) => {
  const s = mk(t);
  seedProfile(s); // profile and mix as of 2026-11-18 (window 22 Oct to 18 Nov)
  recompute(s);
  const weekly = () => rollingTexts(s).filter((x) => x.startsWith('[weekly]'));
  assert.deepEqual(
    weekly().map((x) => x.slice(0, 27)),
    [
      '[weekly] Week of 2026-09-28',
      '[weekly] Week of 2026-10-05',
      '[weekly] Week of 2026-10-12',
      '[weekly] Week of 2026-10-19',
      '[weekly] Week of 2026-10-26',
    ],
  );
  assert.ok(weekly().includes('[weekly] Week of 2026-10-05: 7 workouts, 280 min'));
  assert.equal(forgetFactKey(s, 'daily', '2026-10-07'), true);
  // right after the forget: no line in any derived file depends on the day
  assert.ok(!rollingTexts(s).some((x) => x.startsWith('[daily] 2026-10-07')));
  assert.ok(!weekly().some((x) => x.startsWith('[weekly] Week of 2026-10-05'))); // the week that contained it
  assert.ok(!rollingTexts(s).some((x) => x.startsWith('Days of data'))); // everything up to 17 Nov includes it
  assert.ok(rollingTexts(s).some((x) => x.startsWith('Workouts logged on'))); // the 28-day window starts after 7 Oct: it does not
  assert.ok(s.view('profile').includes('4-week average')); // nor does the 28 days ending 18 Nov
  assert.equal(weekly().length, 4);
  assert.deepEqual(forgottenRaw(s), ['day:2026-10-07']); // a day, never content
  assert.deepEqual(suppressedTypes(s), { types: [], keys: [], days: ['2026-10-07'] });
  // the recompute leaves the day out and SAYS so (a count, never the date)
  for (let i = 0; i < 2; i++) {
    assert.equal(recompute(s), true);
    assert.ok(!rollingTexts(s).some((x) => x.startsWith('[daily] 2026-10-07')));
    assert.ok(weekly().includes('[weekly] Week of 2026-10-05: 6 workouts, 240 min (1 forgotten day left out)'));
    assert.ok(rollingTexts(s).includes('Days of data: 9 (ending 2026-11-17) (1 forgotten day left out)'));
  }
  assert.ok(!memoryIndex(s).includes('2026-10-07'));
  // a daily fact for that day cannot be written by any public path
  assert.equal(s.insert('rolling', dayFact(7), ROLL_SRC()), false);
  assert.match(s.lastError, /suppressed/);
  assert.equal(s.insert('rolling', dayFact(30), ROLL_SRC()), true); // another day is fine
  // a day inside the 28-day coverage window and the profile window: those aggregates go at once
  assert.equal(forgetFactKey(s, 'daily', '2026-10-25'), true);
  assert.equal(s.view('profile'), null); // profile and mix covered the 25th: both deleted
  assert.ok(!rollingTexts(s).some((x) => x.startsWith('Workouts logged on'))); // coverage too
  assert.ok(!weekly().some((x) => x.startsWith('[weekly] Week of 2026-10-19')));
  const index = memoryIndex(s);
  assert.ok(!index.includes('4-week average') && !index.includes('Last 4 weeks') && !index.includes('Workouts logged on'));
  assert.equal(recompute(s), true);
  assert.ok(rollingTexts(s).includes('Workouts logged on 7 of the 28 days ending 2026-11-17 (1 forgotten day left out)')); // 8 logged days from 21 Oct, minus the 25th
  assert.ok(rollingTexts(s).includes('[weekly] Week of 2026-10-19: 6 workouts, 240 min (1 forgotten day left out)'));
  assert.ok(rollingTexts(s).includes('Days of data: 9 (ending 2026-11-17) (2 forgotten days left out)'));
  // restore lifts the days; weekly and mix keys still use the plain key entries
  assert.equal(restoreFactKey(s, 'daily', '2026-10-07'), true);
  assert.equal(restoreFactKey(s, 'daily', '2026-10-25'), true);
  assert.deepEqual(forgottenRaw(s), []);
  assert.equal(recompute(s), true);
  assert.equal(rollingTexts(s).filter((x) => x.startsWith('[daily]')).length, 28);
  assert.ok(rollingTexts(s).includes('Workouts logged on 8 of the 28 days ending 2026-11-17')); // complete again: no note
  assert.equal(forgetFactKey(s, 'weekly', '2026-09-28'), true);
  assert.deepEqual(forgottenRaw(s), ['key:weekly:2026-09-28']);
  assert.deepEqual(suppressedTypes(s), { types: [], keys: [{ type: 'weekly', key: '2026-09-28' }], days: [] });
  assert.ok(!rollingTexts(s).some((x) => x.startsWith('[weekly] Week of 2026-09-28')));
  assert.equal(recompute(s), true);
  assert.ok(!rollingTexts(s).some((x) => x.startsWith('[weekly] Week of 2026-09-28')));
  assert.ok(memoryIndex(s) && !memoryIndex(s).includes('day:')); // never listed
});

test('forgetFactKey on a mix removes only that activity; the last one removes the line', (t) => {
  const s = mk(t);
  seedProfile(s);
  assert.equal(forgetFactKey(s, 'mix', 'Walking'), true);
  assert.ok(s.view('profile').includes('Last 4 weeks by type: Running 6, Strength training 2 (as of 2026-11-18)'));
  const doc = s.read('profile');
  const mixWithWalking = F.mix({
    items: [
      { activity: 'Running', count: 1 },
      { activity: 'Walking', count: 1 },
    ],
    asOf: '2026-11-18',
  });
  assert.equal(s.replaceFacts('profile', [doc.facts[0], mixWithWalking], doc.sources), false); // the key is suppressed
  assert.equal(forgetFactKey(s, 'mix', 'Running'), true);
  assert.equal(forgetFactKey(s, 'mix', 'Strength training'), true);
  assert.ok(!s.view('profile').includes('Last 4 weeks by type'));
  assert.ok(s.view('profile').includes('4-week average'));
  for (const [type, key] of [
    ['coverage', 'x'],
    ['daily', '2026-13-45'],
    ['daily', 'Running'],
    ['mix', 'Skydiving'],
    ['mix', '2026-10-01'],
    ['weekly', ''],
    ['bogus', '2026-10-01'],
    ['daily', undefined],
  ]) {
    assert.equal(forgetFactKey(s, type, key), false, `${type} ${key}`);
    assert.equal(restoreFactKey(s, type, key), false);
  }
});

test('callers cannot write a suppressed type or key through any public path', (t) => {
  const s = mk(t);
  seedProfile(s);
  forgetFactType(s, 'weekly');
  forgetFactKey(s, 'daily', '2026-10-05');
  forgetFactKey(s, 'mix', 'Walking');
  const wk = F.weekly({ weekStart: '2026-09-07', count: 3, minutes: 120 });
  const d5 = dayFact(5);
  const mixW = F.mix({ items: [{ activity: 'Walking', count: 2 }], asOf: '2026-11-18' });
  const before = snapshot(s);
  const doc = s.read('rolling');
  assert.equal(s.insert('rolling', wk, ROLL_SRC()), false);
  assert.match(s.lastError, /suppressed/);
  assert.equal(s.insert('rolling', d5, ROLL_SRC()), false);
  assert.equal(s.replaceFacts('rolling', [...doc.facts, wk], doc.sources), false);
  assert.equal(s.replaceFacts('rolling', [...doc.facts, d5], doc.sources), false);
  assert.equal(s.strReplace('rolling', doc.facts[0].text, wk), false);
  assert.equal(s.strReplace('rolling', doc.facts[0].text, d5), false);
  assert.equal(s.insert('profile', mixW, ROLL_SRC()), false);
  assert.equal(s.replaceFacts('profile', [mixW], [ROLL_SRC()]), false);
  assert.deepEqual(snapshot(s), before);
  // creating the file from nothing is refused too
  s.delete('rolling');
  assert.equal(s.create('rolling', [wk], [ROLL_SRC()]), false);
  assert.equal(s.create('rolling', [d5], [ROLL_SRC()]), false);
  assert.equal(s.create('rolling', [dayFact(6)], [ROLL_SRC()]), true); // another date is fine
  assert.equal(s.view('rolling').includes('2026-10-05'), false);
});

test('a damaged forgotten.json (with the new entries) fails closed', (t) => {
  const s = mk(t);
  seedProfile(s);
  forgetFactType(s, 'daily');
  forgetFactKey(s, 'weekly', '2026-09-14');
  forgetFactKey(s, 'daily', '2026-10-05');
  const f = path.join(s.dir, 'forgotten.json');
  const good = fs.readFileSync(f, 'utf8');
  const bad = [
    '["type:bogus"]',
    '["type:daily:extra"]',
    '["key:daily:2026-13-45"]',
    '["key:daily:2026-10-05"]',
    '["day:2026-13-45"]',
    '["day:2026-10-5"]',
    '["day:2026-10-05 "]',
    '["day:"]',
    '["key:coverage:x"]',
    '["key:mix:Skydiving"]',
    '["type:daily","type:daily"]',
    '["key:daily:2026-10-05 "]',
    '[{"type":"daily"}]',
    '["type:Daily"]',
    '{"types":["daily"]}',
    '["Heart rate 180 bpm"]',
  ];
  for (const c of bad) {
    fs.writeFileSync(f, c);
    assert.throws(() => memoryIndex(s), MemoryUnavailableError, c);
    assert.throws(() => s.view('rolling'), MemoryUnavailableError, c);
    assert.throws(() => suppressedTypes(s), MemoryUnavailableError, c);
    assert.throws(() => s.insert('rolling', dayFact(3), ROLL_SRC()), MemoryUnavailableError, c);
    assert.throws(() => forgetFactType(s, 'weekly'), MemoryUnavailableError, c);
    assert.throws(() => restoreFactType(s, 'daily'), MemoryUnavailableError, c);
  }
  fs.writeFileSync(f, good);
  assert.deepEqual(suppressedTypes(s), { types: ['daily'], keys: [{ type: 'weekly', key: '2026-09-14' }], days: ['2026-10-05'] });
});

test('the type and key operations are journaled: a stop after any step is finished before anything is read', (t) => {
  /** @type {Record<string, [(s: MemoryStore) => boolean, RegExp]>} */
  const ops = {
    'forgetFactType daily': [(s) => forgetFactType(s, 'daily'), /\[daily\]/],
    'forgetFactType mix': [(s) => forgetFactType(s, 'mix'), /Last 4 weeks/],
    'forgetFactKey daily': [(s) => forgetFactKey(s, 'daily', '2026-10-05'), /\[daily\] 2026-10-05/],
    'forgetFactKey mix': [(s) => forgetFactKey(s, 'mix', 'Walking'), /Walking/],
  };
  for (const [name, [run, gone]] of Object.entries(ops)) {
    const setup = (s) => {
      seedProfile(s);
    };
    const clean = flaky(t);
    setup(clean.s);
    clean.ctl.n = 0;
    assert.equal(run(clean.s), true, name);
    const total = clean.ctl.n;
    const want = snapshot(clean.s);
    assert.ok(total >= 4, `${name}: ${total} steps`); // journal, suppression, rewrite, journal removal
    assert.ok(!gone.test(memoryIndex(clean.s)), name);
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
        assert.throws(() => s.view('rolling'), MemoryUnavailableError, `${name} k=${k}`); // reads are blocked
        assert.throws(() => s.view('profile'), MemoryUnavailableError, `${name} k=${k}`);
        ctl.k = ctl.n;
        assert.throws(() => memoryIndex(s), MemoryUnavailableError, `${name} k=${k}`);
      }
      ctl.k = null;
      if (k === 1) assert.equal(run(s), true); // the journal itself was not written
      const p = memoryIndex(s); // the next read finishes it
      assert.ok(!gone.test(p), `${name} k=${k}`);
      assert.equal(s.readJournal(), null);
      assert.deepEqual(snapshot(s), want, `${name} k=${k}`);
    }
  }
});

test('forget on a derived line now points at the type and key operations', (t) => {
  const s = mk(t);
  seedProfile(s);
  assert.equal(forget(s, 'rolling', '[daily] 2026-10-05'), false);
  assert.match(s.lastError, /forgetFactType or forgetFactKey/);
});

test('across whole operations, every rename follows a temp sync and precedes a directory sync, and every delete is followed by one', (t) => {
  const rec = recording();
  const s = mk(t, U(1), rec.opts);
  seedProfile(s);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3), 'too_long');
  changePreference(s, { reason: 'too_early', why: 'other', now: NOW });
  tap(s, R(4), 'too_early', later);
  tap(s, R(5), 'too_early', later);
  forget(s, PREFS_FILE, 'Declined 2 suggestions as too early');
  forgetFactType(s, 'daily');
  forgetFactKey(s, 'mix', 'Walking');
  forgetDerived(s, 'profile');
  fs.writeFileSync(path.join(s.dir, `feedback/recommendations.md${TEMP_SUFFIX}`), 'old facts');
  memoryIndex(s);
  const calls = rec.calls;
  const renames = calls.filter((c) => c[0] === 'rename').length;
  const removes = calls.filter((c) => c[0] === 'remove').length;
  assert.ok(renames > 20 && removes > 3, `${renames} renames, ${removes} removes`);
  calls.forEach(([name, a, b], i) => {
    if (name === 'rename') {
      assert.deepEqual(calls[i - 1], ['fsyncFile', a], `rename #${i}: the temp file is synced right before`);
      assert.deepEqual(calls[i + 1], ['fsyncDir', path.dirname(b)], `rename #${i}: the directory is synced right after`);
      assert.ok(calls.slice(0, i).some((c) => c[0] === 'writeFile' && c[1] === a));
    }
    if (name === 'remove')
      assert.deepEqual(calls[i + 1], ['fsyncDir', path.dirname(a)], `remove #${i}: the directory is synced right after`);
  });
});

// ---------- aggregates over dates may not cover a forgotten day unless the computation excluded it ----------
test('a weekly (or coverage, profile, mix) fact covering a forgotten day is refused unless it lists the day as excluded', (t) => {
  const s = mk(t);
  seedProfile(s);
  s.delete('rolling');
  const src = ROLL_SRC();
  assert.equal(s.create('rolling', [dayFact(1)], [src]), true);
  assert.equal(forgetFactKey(s, 'daily', '2026-10-07'), true);
  assert.equal(forgetFactKey(s, 'daily', '2026-10-25'), true);
  const wk = (o = {}) => F.weekly({ weekStart: '2026-10-05', count: 6, minutes: 240, ...o });
  // a normal write that forgot to exclude the day is refused ...
  assert.equal(s.insert('rolling', wk(), src), false);
  assert.match(s.lastError, /forgotten day 2026-10-07 without excluding it/);
  assert.ok(!s.view('rolling').includes('Week of 2026-10-05'));
  assert.equal(s.replaceFacts('rolling', [...s.read('rolling').facts, wk()], s.read('rolling').sources), false); // nor by a whole-file write
  // ... with the day excluded it is accepted, and the line records nothing extra
  assert.equal(wk({ excludedDays: ['2026-10-07'] }).text, `${wk().text} (1 forgotten day left out)`); // a count, never the date
  assert.ok(!wk({ excludedDays: ['2026-10-07'] }).text.includes('2026-10-07'));
  assert.equal(s.insert('rolling', wk({ excludedDays: ['2026-10-07'] }), src), true);
  assert.ok(s.view('rolling').includes('[weekly] Week of 2026-10-05: 6 workouts, 240 min (1 forgotten day left out)\n'));
  // a week without any forgotten day needs nothing
  assert.equal(s.insert('rolling', F.weekly({ weekStart: '2026-10-12', count: 7, minutes: 280 }), src), true);
  // the line that is already there is carried along by any later write
  assert.equal(s.insert('rolling', F.weekly({ weekStart: '2026-10-19', count: 6, minutes: 240, excludedDays: ['2026-10-25'] }), src), true);
  assert.equal(s.insert('rolling', dayFact(30), src), true);
  // coverage over a window holding a forgotten day
  assert.equal(s.insert('rolling', F.coverage({ workoutDays: 8, windowDays: 28, endDate: '2026-11-17' }), src), false);
  assert.equal(
    s.insert('rolling', F.coverage({ workoutDays: 7, windowDays: 28, endDate: '2026-11-17', excludedDays: ['2026-10-25'] }), src),
    true,
  );
  // profile average and mix (28 days ending as-of)
  const prof = (o = {}) => F.profile({ perWeek: 3, asOf: '2026-11-18', validUntil: '2026-11-19', ...o });
  const mix = (o = {}) => F.mix({ items: [{ activity: 'Running', count: 6 }], asOf: '2026-11-18', ...o });
  s.delete('profile');
  assert.equal(s.create('profile', [prof(), mix()], [src]), false);
  assert.equal(s.create('profile', [prof({ excludedDays: ['2026-10-25'] }), mix({ excludedDays: ['2026-10-25'] })], [src]), true);
  assert.equal(prof({ excludedDays: ['2026-10-25'] }).text, `${prof().text} (1 forgotten day left out)`);
});

test("excludedDays must be real, unique days inside the fact's own range", () => {
  const wk = (excludedDays) => () => F.weekly({ weekStart: '2026-10-05', count: 6, minutes: 240, excludedDays });
  for (const bad of [['2026-10-04'], ['2026-10-12'], ['2026-10-07', '2026-10-07'], ['2026-13-07'], ['yesterday'], [5], 'x'])
    assert.throws(wk(bad), TypeError, JSON.stringify(bad));
  assert.doesNotThrow(wk(['2026-10-05', '2026-10-11']));
  assert.doesNotThrow(wk(undefined));
  assert.throws(() => F.coverage({ workoutDays: 1, windowDays: 7, endDate: '2026-11-17', excludedDays: ['2026-11-10'] }), TypeError); // before the 7-day window
  assert.doesNotThrow(() => F.coverage({ workoutDays: 1, windowDays: 7, endDate: '2026-11-17', excludedDays: ['2026-11-11'] }));
});

// ---------- a mix that excludes a forgotten day survives forgetting one of its activities ----------
test('forget a day, recompute the mix with it excluded, then forget an activity: the journal completes and memory stays readable', (t) => {
  const s = mk(t);
  seedProfile(s);
  assert.equal(forgetFactKey(s, 'daily', '2026-10-25'), true); // profile and mix covered the 25th: both deleted
  assert.equal(s.view('profile'), null);
  const day = ['2026-10-25'];
  const prof = F.profile({ perWeek: 3, asOf: '2026-11-18', validUntil: '2026-11-19', excludedDays: day });
  const mix = F.mix({
    items: [
      { activity: 'Running', count: 6 },
      { activity: 'Walking', count: 4 },
    ],
    asOf: '2026-11-18',
    excludedDays: day,
  });
  assert.equal(s.create('profile', [prof, mix], [ROLL_SRC()]), true); // the recompute, with the day left out
  assert.ok(s.view('profile').includes('(as of 2026-11-18) (1 forgotten day left out)'));
  assert.equal(forgetFactKey(s, 'mix', 'Walking'), true); // allowed even when the mix leaves forgotten days out
  assert.equal(s.readJournal(), null);
  assert.ok(s.view('profile').includes('Last 4 weeks by type: Running 6 (as of 2026-11-18) (1 forgotten day left out)'));
  assert.ok(!memoryIndex(s).includes('Walking'));
  assert.equal(forgetFactKey(s, 'mix', 'Running'), true); // the last activity: the mix line goes, the rest stays
  assert.ok(!s.view('profile').includes('Last 4 weeks'));
  assert.ok(s.view('profile').includes('4-week average'));
  assertLintedAndSourced(s);
  // a rebuilt line is not a way around the rule: it must leave out at least as many days as are forgotten in its window
  assert.equal(forgetFactKey(s, 'daily', '2026-10-26'), true);
  const rebuilt = F.mix({ items: [{ activity: 'Cycling', count: 1 }], asOf: '2026-11-18', excludedCount: 1 });
  assert.equal(s.view('profile'), null); // forgetting the 26th deleted the aggregates covering it
  assert.equal(s.create('profile', [rebuilt], [ROLL_SRC()]), false); // two days forgotten in the window, only one left out
  assert.match(String(s.lastError), /without (excluding it|naming them)/, String(s.lastError));
  assert.equal(
    s.create(
      'profile',
      [F.mix({ items: [{ activity: 'Cycling', count: 1 }], asOf: '2026-11-18', excludedDays: ['2026-10-25', '2026-10-26'] })],
      [ROLL_SRC()],
    ),
    true,
    String(s.lastError),
  );
});

test('a caller cannot create a new aggregate over a forgotten day with only a count of excluded days', (t) => {
  const s = mk(t);
  seedProfile(s);
  s.delete('rolling');
  s.delete('profile');
  assert.equal(s.create('rolling', [dayFact(1)], [ROLL_SRC()]), true);
  assert.equal(forgetFactKey(s, 'daily', '2026-10-07'), true);
  const src = ROLL_SRC();
  const wk = (o) => F.weekly({ weekStart: '2026-10-05', count: 6, minutes: 240, ...o });
  const mix = (o) => F.mix({ items: [{ activity: 'Running', count: 6 }], asOf: '2026-10-20', ...o }); // its 28 days include 7 Oct
  // a count alone is not an exclusion: the new line must name the day it left out
  for (const attempt of [
    () => s.insert('rolling', wk({ excludedCount: 1 }), src),
    () => s.replaceFacts('rolling', [dayFact(1), wk({ excludedCount: 1 })], [src]),
    () => s.insert('rolling', F.coverage({ workoutDays: 3, windowDays: 84, endDate: '2026-11-17', excludedCount: 5 }), src),
    () => s.create('profile', [mix({ excludedCount: 1 })], [src]),
  ]) {
    assert.equal(attempt(), false);
    assert.match(String(s.lastError), /without naming them/);
  }
  assert.ok(!s.view('rolling').includes('Week of 2026-10-05'));
  // naming the actual day is accepted, and the line reads the same
  assert.equal(s.insert('rolling', wk({ excludedDays: ['2026-10-07'] }), src), true);
  assert.equal(s.create('profile', [mix({ excludedDays: ['2026-10-07'] })], [src]), true);
  // an unchanged stored line, carried along by a later write, is not re-checked
  assert.equal(s.insert('rolling', dayFact(2), src), true);
  assert.ok(s.view('rolling').includes('Week of 2026-10-05: 6 workouts, 240 min (1 forgotten day left out)'));
});

test('an aggregate cannot claim more left-out days than its window or its measurement allows', () => {
  const bad = [
    () => F.coverage({ workoutDays: 1, windowDays: 7, endDate: '2026-11-17', excludedCount: 400 }),
    () => F.coverage({ workoutDays: 1, windowDays: 7, endDate: '2026-11-17', excludedCount: 7 }), // 1 logged + 7 left out > 7
    () => F.coverage({ workoutDays: 5, windowDays: 7, endDate: '2026-11-17', excludedCount: 3 }), // 5 logged + 3 left out > 7
    () => F.coverage({ workoutDays: 0, windowDays: 28, endDate: '2026-11-17', excludedCount: 29 }),
    () => F.weekly({ weekStart: '2026-10-05', count: 3, minutes: 90, excludedCount: 8 }),
    () => F.profile({ perWeek: 3, asOf: '2026-11-18', validUntil: '2026-11-19', excludedCount: 29 }),
    () => F.mix({ items: [{ activity: 'Running', count: 1 }], asOf: '2026-11-18', excludedCount: 29 }),
    () => F.thin({ days: 9, endDate: '2026-11-17', excludedCount: 401 }),
    () => F.weekly({ weekStart: '2026-10-05', count: 3, minutes: 90, excludedCount: -1 }),
    () => F.weekly({ weekStart: '2026-10-05', count: 3, minutes: 90, excludedCount: 1.5 }),
    () => F.weekly({ weekStart: '2026-10-05', count: 3, minutes: 90, excludedDays: ['2026-10-07'], excludedCount: 2 }), // dates and count disagree
  ];
  bad.forEach((b, i) => assert.throws(b, TypeError, String(i)));
  assert.doesNotThrow(() => F.coverage({ workoutDays: 5, windowDays: 7, endDate: '2026-11-17', excludedCount: 2 })); // exactly fills the window
  assert.throws(() => F.weekly({ weekStart: '2026-10-05', count: 3, minutes: 90, excludedCount: 7 }), TypeError); // seven left out cannot leave 3 workouts
  assert.doesNotThrow(() => F.weekly({ weekStart: '2026-10-05', count: 0, minutes: 0, excludedCount: 7 }));
  assert.doesNotThrow(() => F.profile({ perWeek: 3, asOf: '2026-11-18', validUntil: '2026-11-19', excludedCount: 28 }));
  assert.equal(reconstructFact('Workouts logged on 1 of the 7 days ending 2026-11-17 (400 forgotten days left out)'), null); // a stored line must be possible too
  assert.equal(reconstructFact('[weekly] Week of 2026-10-05: 3 workouts, 90 min (9 forgotten days left out)'), null);
});

test('a caller cannot claim left-out days it does not name, or name days that are not forgotten', (t) => {
  const s = mk(t);
  const wk = (o) => F.weekly({ weekStart: '2026-10-05', count: 6, minutes: 240, ...o });
  // no day is forgotten at all: a claim of left-out days has nothing behind it
  assert.equal(s.create('rolling', [wk({ excludedCount: 1 })], [ROLL_SRC()]), false);
  assert.match(s.lastError, /without naming them/);
  assert.equal(s.create('rolling', [wk({ excludedDays: ['2026-10-07'] })], [ROLL_SRC()]), false);
  assert.match(s.lastError, /2026-10-07, which is not a forgotten day/);
  assert.equal(s.create('rolling', [wk()], [ROLL_SRC()]), true); // no claim, no forgotten day: fine
  assert.equal(forgetFactKey(s, 'daily', '2026-10-07'), true); // that week's line goes
  assert.equal(s.view('rolling'), null); // it was the only line
  assert.equal(s.create('rolling', [wk({ excludedDays: ['2026-10-07'] })], [ROLL_SRC()]), true); // now the claim is true and named
  assert.equal(
    s.insert('rolling', F.weekly({ weekStart: '2026-10-12', count: 1, minutes: 30, excludedDays: ['2026-10-14'] }), ROLL_SRC()),
    false,
  ); // 14 Oct is not forgotten
});
