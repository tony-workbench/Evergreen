// The fact constructors: what they refuse, one value per thing, and one canonical line.
/** @import { StoreFact, StoreSource } from '../src/types.mjs' */
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  MemoryUnavailableError,
  F,
  S,
  FILE_KINDS,
  REASONS,
  WHY,
  ACTIVITIES,
  ROLL_ACTIVITIES,
  DAYS,
  DERIVED_KINDS,
  validateDocument,
  reconstructFact,
} from '../src/store/index.mjs';
import { DERIVE } from '../src/store/memory-store.mjs';
import { cov, NOW, R } from './store-helpers.mjs';
import { mk, create, SRC, D } from './helpers/store-memory.mjs';
import { wrong } from './helpers/wrong.mjs';

test('constructors refuse values outside the closed sets', () => {
  const bad = [
    () => F.tap({ recId: R(1), activity: 'run; heart rate 180', weekday: 3, hour: 7, reason: 'too_early' }),
    () => F.tap({ recId: R(1), activity: 'run', weekday: 3, hour: 7, reason: 'because' }),
    () => F.daily({ date: '2026-10-01', items: [{ activity: 'Skydiving', minutes: 5 }] }),
    () => F.daily({ date: '2026-10-01', items: [{ activity: 'Running', minutes: 99999 }] }),
    () => F.daily({ date: '2026-13-01', items: [{ activity: 'Running', minutes: 5 }] }),
    () => F.weekly({ weekStart: '2026-09-28', count: -1, minutes: 5 }),
    () => F.profile({ perWeek: wrong('a lot'), asOf: '2026-11-18', validUntil: '2026-11-19' }),
    () => F.mix({ items: [{ activity: 'Running', count: 1.5 }], asOf: '2026-11-18' }),
    () => F.coverage({ workoutDays: wrong('5'), windowDays: 28 }),
    () => F.change({ reason: 'too_early', date: 'yesterday', why: 'other' }),
    () => F.history({ reason: 'too_early', count: 2, at: '2026-11-18T12:00:00.000Z', why: 'because I said so' }),
    () => F.history({ reason: 'too_early', count: 0, at: '2026-11-18T12:00:00.000Z', why: 'other' }),
    () => S.history({ reason: 'too_early', changedAt: '2026-11-18T12:00:00.000Z', why: 'other', ids: [], at: NOW }),
    () => S.history({ reason: 'too_early', changedAt: '2026-11-18T12:00:00.000Z', why: 'other', ids: [R(1), R(1)], at: NOW }), // not unique
    () => S.history({ reason: 'too_early', changedAt: '2026-11-18T12:00:00.000Z', why: 'other', ids: ['heart_rate_180'], at: NOW }),
    () => S.tap({ recId: 'r 1', reason: 'too_early', at: NOW }),
    () => S.roll({ date: '2026-11-18', at: 'noon' }),
  ];
  for (const b of bad) assert.throws(b, TypeError);
});

test('recommendation ids must be rec_ plus 8 to 32 lowercase hex', () => {
  const tap = (id) => F.tap({ recId: id, activity: 'run', weekday: 3, hour: 7, reason: 'too_early' });
  for (const bad of [
    'heart_rate_180',
    'rec_heart_rate_180',
    'r1',
    'rec_ABCDEF12',
    'rec_1234567',
    `rec_${'a'.repeat(33)}`,
    'rec_0000000g',
    'rec-00000001',
    ' rec_00000001',
    'rec_00000001\n',
    '',
    null,
    5,
  ]) {
    assert.throws(() => tap(bad), TypeError, String(bad));
    assert.throws(() => S.tap({ recId: wrong(bad), reason: 'too_early', at: NOW }), TypeError, String(bad));
  }
  for (const good of ['rec_00000001', 'rec_deadbeef', `rec_${'f'.repeat(32)}`]) assert.match(tap(good).text, /\(recommendation rec_/);
});

test('the 4-week average is a whole number of workouts over 4 weeks: quarters only, rendered exactly, never rounded', () => {
  const p = (perWeek) => F.profile({ perWeek, asOf: '2026-11-18', validUntil: '2026-11-19' }).text;
  assert.match(p(1.25), /^4-week average: 1\.25 workouts per week/);
  assert.match(p(3), /^4-week average: 3 workouts per week/);
  assert.match(p(3.5), /^4-week average: 3\.5 workouts/);
  assert.match(p(0.75), /^4-week average: 0\.75 workouts/);
  assert.ok(!p(1.25).includes('1.3'));
  // what an integer count over 4 weeks cannot give is refused, whatever its decimals
  for (const bad of [3.1, 0.07, 1.3, 2.6, 0.1, 3.01, 1.234, 0.1 + 0.2, 1 / 3, 1e-7, -1, 1000, NaN, Infinity, 2.005])
    assert.throws(() => p(bad), TypeError, String(bad));
  // built from the underlying count: workouts / 4
  const w = (workouts, extra = {}) => F.profile({ workouts, asOf: '2026-11-18', validUntil: '2026-11-19', ...extra }).text;
  assert.match(w(13), /^4-week average: 3\.25 workouts/);
  assert.match(w(12), /^4-week average: 3 workouts/);
  assert.match(w(0), /^4-week average: 0 workouts/);
  for (const bad of [12.5, -1, '12', 400, NaN, 1.5]) assert.throws(() => w(bad), TypeError, String(bad));
  assert.throws(() => w(13, { perWeek: 3.5 }), TypeError); // the two must agree
  assert.doesNotThrow(() => w(13, { perWeek: 3.25 }));
  // a left-out day counts as unlogged: the 28-day window and the quarters stay
  assert.match(
    w(13, { excludedDays: ['2026-10-25'] }),
    /3\.25 workouts per week \(as of 2026-11-18, valid until 2026-11-19\) \(1 forgotten day left out\)$/,
  );
  assert.throws(() => F.profile({ perWeek: 3.1, asOf: '2026-11-18', validUntil: '2026-11-19', excludedDays: ['2026-10-25'] }), TypeError);
  assert.equal(reconstructFact('4-week average: 3.1 workouts per week (as of 2026-11-18, valid until 2026-11-19)'), null); // nor is a stored line
});

test('a weekly fact fits the days that remain: an entirely excluded week has no workouts and no minutes', () => {
  const wk = (o) => () => F.weekly({ weekStart: '2026-10-05', count: 3, minutes: 90, ...o });
  const all = ['2026-10-05', '2026-10-06', '2026-10-07', '2026-10-08', '2026-10-09', '2026-10-10', '2026-10-11'];
  assert.throws(wk({ excludedDays: all }), TypeError); // all seven left out, yet 3 workouts and 90 minutes
  assert.throws(wk({ excludedCount: 7 }), TypeError);
  assert.doesNotThrow(() => F.weekly({ weekStart: '2026-10-05', count: 0, minutes: 0, excludedDays: all }));
  assert.equal(
    F.weekly({ weekStart: '2026-10-05', count: 0, minutes: 0, excludedCount: 7 }).text,
    '[weekly] Week of 2026-10-05: 0 workouts, 0 min (7 forgotten days left out)',
  );
  // minutes fit in the remaining days (1440 a day)
  assert.doesNotThrow(() => F.weekly({ weekStart: '2026-10-05', count: 1, minutes: 1440, excludedCount: 6 }));
  assert.throws(() => F.weekly({ weekStart: '2026-10-05', count: 1, minutes: 1441, excludedCount: 6 }), TypeError);
  assert.throws(() => F.weekly({ weekStart: '2026-10-05', count: 1, minutes: 2881, excludedCount: 5 }), TypeError);
  assert.equal(reconstructFact('[weekly] Week of 2026-10-05: 3 workouts, 90 min (7 forgotten days left out)'), null); // nor is a stored line
});

test('definitions are deep-frozen: mutation attempts throw and change nothing', (t) => {
  const { s } = mk(t);
  const header = '<!-- idx: tier=pinned; summary=Rolling workout summaries: daily 28 days, weekly 12 weeks -->\n# Rolling summaries\n';
  const attempts = [
    () => {
      FILE_KINDS.profile.summary = 'Anything 5';
    },
    () => {
      FILE_KINDS.profile.path = '../x.md';
    },
    () => {
      FILE_KINDS.profile.tier = 'hot';
    },
    () => {
      FILE_KINDS.profile.facts.push('daily');
    },
    () => {
      FILE_KINDS.profile.facts[0] = 'tap';
    },
    () => {
      wrong(FILE_KINDS).evil = { tier: 'pinned', summary: 'x', title: 'x', path: 'x.md', facts: [] };
    },
    () => {
      delete FILE_KINDS.profile;
    },
    () => {
      REASONS.too_early = 'whatever';
    },
    () => {
      wrong(REASONS).extra = 'x';
    },
    () => {
      WHY.other = 'x';
    },
    () => {
      ACTIVITIES.push('skydiving');
    },
    () => {
      ROLL_ACTIVITIES[0] = 'Heart rate';
    },
    () => {
      DAYS[0] = 'Sun';
    },
    () => {
      DERIVED_KINDS.push('feedback');
    },
  ];
  for (const a of attempts) assert.throws(a, TypeError);
  const frozen = (o) => Object.isFrozen(o) && Object.values(o).every((v) => typeof v !== 'object' || v === null || frozen(v));
  for (const o of [FILE_KINDS, REASONS, WHY, ACTIVITIES, ROLL_ACTIVITIES, DAYS, DERIVED_KINDS, F, S]) assert.ok(frozen(o));
  assert.equal(create(s), true);
  assert.ok(s.view('rolling').startsWith(header));
  assert.deepEqual(Object.keys(FILE_KINDS).sort(), ['feedback', 'history', 'preferences', 'profile', 'rolling']);
  const fct = cov(1);
  assert.throws(() => {
    fct.text = 'Heart rate 180 bpm';
  }, TypeError);
});

test('constructors check numbers against each other', () => {
  const day = (activity, minutes) => ({ activity, minutes });
  const bad = [
    () => F.coverage({ workoutDays: 5, windowDays: 28 }), // no end date
    () => F.coverage({ workoutDays: 5, windowDays: 28, endDate: '2026-02-30' }),
    () => F.thin({ days: 3 }),
    () => F.thin({ days: 3, endDate: 'yesterday' }),
    () => F.coverage({ workoutDays: 99, windowDays: 28, endDate: '2026-11-17' }),
    () => F.coverage({ workoutDays: 29, windowDays: 28, endDate: '2026-11-17' }),
    () => F.coverage({ workoutDays: 1, windowDays: 30, endDate: '2026-11-17' }),
    () => F.thin({ days: 1000, endDate: '2026-11-17' }),
    () => F.daily({ date: '2026-10-01', items: [day('Running', 1000), day('Walking', 500)] }), // more than a day
    () => F.daily({ date: '2026-10-01', items: [day('Running', 10), day('Running', 20)] }), // repeated activity
    () => F.daily({ date: '2026-10-01', items: [day('Running', 0)] }),
    () => F.weekly({ weekStart: '2026-09-08', count: 3, minutes: 120 }), // a Tuesday
    () => F.weekly({ weekStart: '2026-09-07', count: 3, minutes: 2 }), // fewer minutes than workouts
    () => F.weekly({ weekStart: '2026-09-07', count: 0, minutes: 5 }),
    () => F.weekly({ weekStart: '2026-09-07', count: 5, minutes: 10081 }),
    () => F.profile({ perWeek: 3, asOf: '2026-11-18', validUntil: '2026-11-20' }), // not the next day
    () => F.profile({ perWeek: 100, asOf: '2026-11-18', validUntil: '2026-11-19' }),
    () =>
      F.mix({
        items: [
          { activity: 'Running', count: 1 },
          { activity: 'Running', count: 2 },
        ],
        asOf: '2026-11-18',
      }),
    () =>
      F.standing({
        reason: 'too_early',
        count: 2,
        slots: [
          { weekday: 3, hour: 7 },
          { weekday: 3, hour: 8 },
          { weekday: 3, hour: 9 },
        ],
      }), // more slots than declines
    () => F.standing({ reason: 'too_early', count: 9, slots: [1, 2, 3, 4, 5, 6].map((h) => ({ weekday: 3, hour: h })) }), // more than 5 slots
    () => F.earlier({ action: 'declined', reason: 'too_early', count: 0 }),
    () => F.earlier({ action: 'declined', reason: 'bored', count: 3 }),
    () => F.earlier({ action: 'maybe', count: 3 }),
    () => S.earlier({ code: 'bored', ids: [{ id: R(1), at: NOW }], at: NOW }),
    () => S.earlier({ code: 'accept', ids: [R(1)], at: NOW }), // no time
    () => F.standing({ reason: 'too_early', count: 1, slots: [{ weekday: 3, hour: 7 }] }),
    () =>
      F.standing({
        reason: 'too_early',
        count: 2,
        slots: [
          { weekday: 8, hour: 7 },
          { weekday: 3, hour: 7 },
        ],
      }),
  ];
  bad.forEach((b, i) => assert.throws(b, TypeError, String(i)));
  assert.match(F.weekly({ weekStart: '2026-09-07', count: 3, minutes: 120 }).text, /Week of 2026-09-07/);
  assert.match(F.daily({ date: '2026-10-01', items: [day('Running', 1000), day('Walking', 440)] }).text, /1000 min, Walking 440 min/);
});

test('constructors read their inputs once: a changing input cannot slip a value past the check', () => {
  let reads = 0;
  const item = {
    get activity() {
      reads++;
      return reads === 1 ? 'Running' : 'Heart rate 180 bpm';
    },
    minutes: 30,
  };
  assert.equal(F.daily({ date: '2026-10-01', items: [item] }).text, '[daily] 2026-10-01: Running 30 min');
  let n = 0;
  const slots = [
    {
      get weekday() {
        return ++n === 1 ? 3 : 99;
      },
      hour: 7,
    },
    { weekday: 4, hour: 8 },
  ];
  assert.match(F.standing({ reason: 'too_early', count: 2, slots }).text, /\(Wed 07:00; Thu 08:00\)/);
  const items = [{ activity: 'Running', count: 2 }];
  const m = F.mix({ items, asOf: '2026-11-18' });
  items[0].count = 5000;
  items.push({ activity: 'Heart rate', count: 1 });
  assert.equal(m.text, 'Last 4 weeks by type: Running 2 (as of 2026-11-18)');
});

test('conflicting facts for the same window, date, week, average or mix are refused', (t) => {
  const { s } = mk(t);
  const day = (date, m) => F.daily({ date, items: [{ activity: 'Running', minutes: m }] });
  const week = (d, c, m) => F.weekly({ weekStart: d, count: c, minutes: m });
  const prof = (n) => F.profile({ perWeek: n, asOf: '2026-11-18', validUntil: '2026-11-19' });
  const mix = (n) => F.mix({ items: [{ activity: 'Running', count: n }], asOf: '2026-11-18' });
  /** @type {[string, StoreFact[]][]} */
  const conflicts = [
    ['profile', [prof(3), prof(4)]],
    ['profile', [mix(1), mix(2)]],
    ['rolling', [F.thin({ days: 3, endDate: '2026-11-17' }), F.thin({ days: 4, endDate: '2026-11-17' })]],
    ['rolling', [day('2026-10-01', 30), day('2026-10-01', 40)]],
    ['rolling', [week('2026-09-07', 3, 120), week('2026-09-07', 2, 100)]],
    ['rolling', [cov(1, 7), cov(2, 7)]],
  ];
  for (const [kind, facts] of conflicts) {
    assert.equal(s.create(kind, facts, [SRC()]), false, `${kind}: ${facts.map((f) => f.text)}`);
    assert.match(s.lastError, /same thing/);
    assert.equal(s.replaceFacts(kind, facts, [SRC()]), false);
    assert.equal(s.view(kind), null);
    assert.equal(s.create(kind, [facts[0]], [SRC()]), true);
    assert.equal(s.insert(kind, facts[1], SRC()), false);
    assert.equal(s.view(kind).includes(facts[1].text), false);
    s.delete(kind);
  }
  assert.equal(s.create('profile', [prof(3), mix(1)], [SRC()]), true);
  assert.equal(
    s.create(
      'rolling',
      [
        cov(1, 7),
        cov(2, 28),
        cov(3, 84),
        day('2026-10-01', 30),
        day('2026-10-02', 40),
        week('2026-09-07', 3, 120),
        week('2026-09-14', 2, 100),
      ],
      [SRC()],
    ),
    true,
  );
});

test('a file that holds conflicting facts is refused on read, and the conflict is the reason', (t) => {
  const conflict = (e) => e instanceof MemoryUnavailableError && /two facts state the same thing/.test(e.message);
  const { s } = mk(t);
  // rolling: two otherwise valid daily facts for one date
  create(s, 'rolling');
  const rolling = path.join(s.dir, 'health/rolling.md');
  const good = fs.readFileSync(rolling, 'utf8');
  const second = '[daily] 2026-10-01: Running 45 min';
  assert.equal(
    validateDocument(
      good.replace('## Sources', `- ${second}\n## Sources`).replace('- [daily] 2026-10-01: Running 30 min\n', ''),
      'rolling',
    ),
    null,
  ); // valid on its own
  assert.ok(reconstructFact(second));
  fs.writeFileSync(rolling, good.replace('## Sources', `- ${second}\n## Sources`));
  assert.throws(() => s.view('rolling'), conflict);
  assert.throws(() => s.read('rolling'), conflict);
  assert.throws(() => s.insert('rolling', D(3), SRC()), conflict);
  fs.writeFileSync(rolling, good);
  assert.ok(s.view('rolling'));
  // profile: two otherwise valid averages
  const prof = (n) => F.profile({ perWeek: n, asOf: '2026-11-18', validUntil: '2026-11-19' });
  assert.equal(s.create('profile', [prof(3)], [SRC()]), true);
  const pf = path.join(s.dir, 'about-user/profile.md');
  const pgood = fs.readFileSync(pf, 'utf8');
  assert.equal(validateDocument(pgood.replace(prof(3).text, prof(4).text), 'profile'), null);
  fs.writeFileSync(pf, pgood.replace('## Sources', `- ${prof(4).text}\n## Sources`));
  assert.throws(() => s.view('profile'), conflict);
  assert.throws(() => s.read('profile'), conflict);
  assert.equal(s.paths().includes('about-user/profile.md'), true);
  fs.writeFileSync(pf, pgood);
  assert.ok(s.view('profile'));
});

test('every fact type has exactly one home file: no type can be written or read in another file', (t) => {
  const { s } = mk(t);
  const samples = {
    tap: F.tap({ recId: R(1), activity: 'run', weekday: 3, hour: 7, reason: 'too_early' }),
    earlier: F.earlier({ action: 'declined', reason: 'too_early', count: 2 }),
    decline: F.decline({ recId: R(1), activity: 'run', weekday: 3, hour: 7 }),
    accept: F.accept({ recId: R(1), activity: 'run', weekday: 3, hour: 7 }),
    standing: F.standing({
      reason: 'too_early',
      count: 2,
      slots: [
        { weekday: 3, hour: 7 },
        { weekday: 3, hour: 8 },
      ],
    }),
    change: F.change({ reason: 'too_early', at: '2026-11-18T12:00:00.000Z', count: 2 }),
    history: F.history({ reason: 'too_early', count: 2, at: '2026-11-18T12:00:00.000Z', why: 'other' }),
    daily: D(1),
    weekly: F.weekly({ weekStart: '2026-09-07', count: 3, minutes: 120 }),
    profile: F.profile({ perWeek: 3, asOf: '2026-11-18', validUntil: '2026-11-19' }),
    mix: F.mix({ items: [{ activity: 'Running', count: 2 }], asOf: '2026-11-18' }),
    coverage: cov(1, 28),
    thin: F.thin({ days: 3, endDate: '2026-11-17' }),
  };
  const kinds = Object.keys(FILE_KINDS);
  const homes = {};
  for (const [type, fact] of Object.entries(samples)) {
    homes[type] = kinds.filter((k) => FILE_KINDS[k].facts.includes(type));
    assert.equal(homes[type].length, 1, `${type} must have one home: ${homes[type]}`);
    for (const k of kinds) {
      const src =
        type === 'tap'
          ? S.tap({ recId: R(1), reason: 'too_early', at: NOW })
          : type === 'accept' || type === 'decline'
            ? S.accept({ recId: R(1), at: NOW })
            : type === 'earlier'
              ? S.earlier({
                  code: 'too_early',
                  ids: [
                    { id: R(1), at: NOW },
                    { id: R(2), at: NOW },
                  ],
                  at: NOW,
                })
              : type === 'history'
                ? S.history({ reason: 'too_early', changedAt: '2026-11-18T12:00:00.000Z', why: 'other', ids: [R(1), R(2)], at: NOW })
                : SRC();
      const derived = ['standing', 'change', 'history'].includes(type);
      if (derived) assert.equal(s.create(k, [fact], [src]), false, `${type} in ${k}: callers cannot write derived facts`);
      const ok = derived ? s[DERIVE](() => s.create(k, [fact], [src])) : s.create(k, [fact], [src]);
      assert.equal(ok, homes[type][0] === k, `${type} in ${k}`);
      if (ok) s.delete(k);
    }
  }
  // the types in each file kind never overlap
  const all = kinds.flatMap((k) => FILE_KINDS[k].facts);
  assert.equal(new Set(all).size, all.length);
  assert.deepEqual(FILE_KINDS.feedback.facts, ['tap', 'decline', 'accept', 'earlier']);
  assert.deepEqual(FILE_KINDS.profile.facts, ['profile', 'mix', 'load', 'regularity', 'body']);
  assert.deepEqual(FILE_KINDS.rolling.facts, ['daily', 'weekly', 'coverage', 'thin', 'today', 'week']);
});

// ---------- canonical order inside one fact, and the count of forgotten days left out ----------
test('lists inside one fact are canonical: every permutation of the items renders the same line', () => {
  const perms = (xs) =>
    xs.length <= 1 ? [xs] : xs.flatMap((x, i) => perms([...xs.slice(0, i), ...xs.slice(i + 1)]).map((p) => [x, ...p]));
  const daily = [
    { activity: 'Walking', minutes: 30 },
    { activity: 'Running', minutes: 40 },
    { activity: 'Yoga', minutes: 20 },
    { activity: 'Cycling', minutes: 15 },
  ];
  const texts = new Set(perms(daily).map((items) => F.daily({ date: '2026-10-01', items }).text));
  assert.deepEqual([...texts], ['[daily] 2026-10-01: Cycling 15 min, Running 40 min, Walking 30 min, Yoga 20 min']);
  const mix = [
    { activity: 'Walking', count: 4 },
    { activity: 'Running', count: 6 },
    { activity: 'Strength training', count: 2 },
    { activity: 'HIIT', count: 1 },
  ];
  const mixTexts = new Set(perms(mix).map((items) => F.mix({ items, asOf: '2026-11-18' }).text));
  assert.deepEqual([...mixTexts], ['Last 4 weeks by type: HIIT 1, Running 6, Strength training 2, Walking 4 (as of 2026-11-18)']);
  // the ids of a fold and of a history entry, in any order, and the excluded days of an aggregate
  const ids = [R(3), R(1), R(2)];
  const foldTexts = new Set(perms(ids).map((p) => S.earlier({ code: 'accept', ids: p.map((id) => ({ id, at: NOW })), at: NOW }).text));
  assert.equal(foldTexts.size, 1);
  assert.ok([...foldTexts][0].endsWith(`ids=${R(1)}@${NOW.toISOString()},${R(2)}@${NOW.toISOString()},${R(3)}@${NOW.toISOString()}`));
  assert.equal(
    new Set(
      perms(ids).map((p) => S.history({ reason: 'too_early', changedAt: '2026-11-18T12:00:00.000Z', why: 'other', ids: p, at: NOW }).text),
    ).size,
    1,
  );
  const days = ['2026-10-07', '2026-10-06', '2026-10-09'];
  assert.equal(new Set(perms(days).map((d) => F.weekly({ weekStart: '2026-10-05', count: 3, minutes: 90, excludedDays: d }).text)).size, 1);
  // the stored lines re-render exactly, and a line that is not canonical is not a fact
  assert.ok(reconstructFact('[daily] 2026-10-01: Cycling 15 min, Running 40 min'));
  assert.equal(reconstructFact('[daily] 2026-10-01: Running 40 min, Cycling 15 min'), null);
  assert.equal(reconstructFact('Last 4 weeks by type: Walking 4, Running 6 (as of 2026-11-18)'), null);
  // the standing slots are an ordered list (the latest declines, oldest first), not a set: their order is kept as given
  assert.match(
    F.standing({
      reason: 'too_early',
      count: 2,
      slots: [
        { weekday: 5, hour: 6 },
        { weekday: 3, hour: 7 },
      ],
    }).text,
    /\(Fri 06:00; Wed 07:00\)/,
  );
  assert.throws(
    () =>
      S.earlier({
        code: 'accept',
        ids: [
          { id: R(1), at: NOW },
          { id: R(1), at: NOW },
        ],
        at: NOW,
      }),
    TypeError,
  ); // an id twice is still refused
});

test('an aggregate that left forgotten days out says how many, never which; a complete one reads as before', () => {
  const day = ['2026-10-25'];
  /** @type {[(input: any) => StoreFact, object, string][]} */
  const cases = [
    [F.weekly, { weekStart: '2026-10-19', count: 6, minutes: 240 }, '[weekly] Week of 2026-10-19: 6 workouts, 240 min'],
    [F.coverage, { workoutDays: 5, windowDays: 28, endDate: '2026-11-17' }, 'Workouts logged on 5 of the 28 days ending 2026-11-17'],
    [
      F.profile,
      { perWeek: 3, asOf: '2026-11-18', validUntil: '2026-11-19' },
      '4-week average: 3 workouts per week (as of 2026-11-18, valid until 2026-11-19)',
    ],
    [F.mix, { items: [{ activity: 'Running', count: 6 }], asOf: '2026-11-18' }, 'Last 4 weeks by type: Running 6 (as of 2026-11-18)'],
    [F.thin, { days: 9, endDate: '2026-11-17' }, 'Days of data: 9 (ending 2026-11-17)'],
  ];
  for (const [make, input, plain] of cases) {
    assert.equal(make(input).text, plain); // no exclusion: as before
    const one = make({ ...input, excludedDays: day });
    assert.equal(one.text, `${plain} (1 forgotten day left out)`);
    assert.ok(!one.text.includes('2026-10-25'));
    assert.equal(make({ ...input, excludedDays: ['2026-10-25', '2026-10-24'] }).text, `${plain} (2 forgotten days left out)`);
    for (const f of [make(input), one]) {
      // preserved on parse
      const back = reconstructFact(f.text);
      assert.equal(back.text, f.text);
      assert.equal(back.excludedCount, f.excludedCount);
    }
    assert.equal(reconstructFact(`${plain} (0 forgotten days left out)`), null); // zero is never written
    assert.equal(reconstructFact(`${plain} (1 forgotten days left out)`), null); // exact wording
    assert.equal(reconstructFact(`${plain} (1 forgotten day left out)`)?.excludedCount, 1);
    assert.throws(() => make({ ...input, excludedDays: ['2099-01-01'] }), TypeError); // a day outside the window
  }
});
