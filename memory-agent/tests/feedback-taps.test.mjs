// Declines with a reason: what is stored, what is refused, and when repeated ones become a standing entry.
import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  MemoryUnavailableError,
  recordFeedback,
  changePreference,
  forget,
  memoryIndex,
  factLines,
  F,
  reconstructFact,
  S,
  FEEDBACK_FILE,
  PREFS_FILE,
  HISTORY_FILE,
} from '../src/store/index.mjs';
import { tapsOf } from '../src/store/derive.mjs';
import { NOW, seedProfile, R, U } from './store-helpers.mjs';
import { mk, tap, all, assertLintedAndSourced, flaky, MEASURE, measure } from './helpers/feedback.mjs';
import { wrong } from './helpers/wrong.mjs';

test('a tap with a valid reason is stored at once as a numbered statement with its source', (t) => {
  const s = mk(t);
  const r = recordFeedback(s, { action: 'declined', recId: R(1), activity: 'run', weekday: 3, hour: 7, reason: 'too_early', now: NOW });
  assert.equal(r.written, true);
  assert.equal(r.promoted, null);
  const text = s.view(FEEDBACK_FILE);
  assert.ok(text.includes(`- Declined 1 run suggested for Wed 07:00 as too early (recommendation ${R(1)})\n`));
  assert.ok(text.includes(`ref=recommendation:${R(1)};`));
});

test('every allowed reason is stored', (t) => {
  const s = mk(t);
  for (const [i, reason] of ['too_early', 'too_late', 'too_long', 'too_hard', 'not_today'].entries()) {
    assert.equal(tap(s, R(i), reason).written, true, reason);
  }
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 5);
});

test('a decline with no valid reason is not stored', (t) => {
  const s = mk(t);
  for (const reason of ['dislike', '', 0, false, 'toString', '__proto__', 'too early', 'TOO_EARLY', ' too_early', {}, []]) {
    assert.equal(
      recordFeedback(s, { action: 'declined', recId: R(1), activity: 'run', weekday: 3, hour: 7, reason: wrong(reason), now: NOW }).written,
      false,
    );
  }
  assert.deepEqual(s.paths(), []);
});

test('only structured, allowlisted fields are accepted', (t) => {
  const s = mk(t);
  const bad = [
    { recId: 'r 1' },
    { recId: '' },
    { recId: 'a'.repeat(41) },
    { recId: 'r\n1' },
    { activity: 'run; heart rate 180 bpm' },
    { activity: 'skydiving' },
    { activity: undefined },
    { weekday: 0 },
    { weekday: 8 },
    { weekday: 'Wed' },
    { weekday: 3.5 },
    { hour: 24 },
    { hour: -1 },
    { hour: '07:00' },
    { hour: 7.5 },
    { now: undefined },
  ];
  for (const o of bad) assert.equal(tap(s, R(1), 'too_early', o).written, false, JSON.stringify(o));
  assert.deepEqual(s.paths(), []);
});

test('two declines with the same reason become one counted statement, not an inference', (t) => {
  const s = mk(t);
  assert.equal(tap(s, R(1)).promoted, null);
  const r2 = tap(s, R(2), 'too_early', { weekday: 5, hour: 6 });
  assert.equal(r2.promoted, 'Declined 2 suggestions as too early (Wed 07:00; Fri 06:00)');
  const prefs = s.view(PREFS_FILE);
  assert.ok(prefs.includes('- Declined 2 suggestions as too early (Wed 07:00; Fri 06:00)\n'));
  assert.match(prefs, /tier=pinned/);
  assert.ok(!/Avoids|Prefers|Often/.test(all(s)));
});

test('a third decline updates the same entry in place', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  tap(s, R(3));
  const prefs = s.view(PREFS_FILE);
  assert.ok(prefs.includes('Declined 3 suggestions as too early (Wed 07:00; Wed 07:00; Wed 07:00)'));
  assert.equal(factLines(prefs).length, 1);
});

test('the standing entry shows the latest five slots by observation time, not insertion order', (t) => {
  // id, hour suggested, observation time. Deliberately out of order; two share a time (tie broken by id).
  const taps = [
    { id: R(5), hour: 15, at: '2026-11-10T09:00:00.000Z' },
    { id: R(1), hour: 11, at: '2026-11-03T09:00:00.000Z' },
    { id: R(7), hour: 17, at: '2026-11-17T09:00:00.000Z' },
    { id: R(3), hour: 13, at: '2026-11-05T09:00:00.000Z' },
    { id: R(2), hour: 12, at: '2026-11-04T09:00:00.000Z' },
    { id: R(6), hour: 16, at: '2026-11-12T09:00:00.000Z' },
    { id: R(4), hour: 14, at: '2026-11-12T09:00:00.000Z' }, // same time as R(6): R(4) comes first
  ];
  // Expected, worked out by hand: by time then id -> R1 R2 R3 R5 R4 R6 R7 (hours 11 12 13 15 14 16 17); latest five: 13 15 14 16 17.
  const want = 'Declined 7 suggestions as too late (latest 5: Wed 13:00; Wed 15:00; Wed 14:00; Wed 16:00; Wed 17:00)';
  const orders = [taps, [...taps].reverse(), [taps[3], taps[6], taps[0], taps[2], taps[1], taps[5], taps[4]]];
  const files = [];
  for (const order of orders) {
    const s = mk(t, U(1));
    let last;
    for (const x of order) last = tap(s, x.id, 'too_late', { hour: x.hour, now: x.at });
    assert.equal(last.promoted, want);
    assert.deepEqual(factLines(s.view(PREFS_FILE)), [`- ${want}`]);
    files.push(s.view(FEEDBACK_FILE) + s.view(PREFS_FILE));
    fs.rmSync(s.dir, { recursive: true });
  }
  assert.equal(files[0], files[1]); // the same taps in any order give byte-identical files
  assert.equal(files[0], files[2]);
});

test('different reasons are counted separately', (t) => {
  const s = mk(t);
  tap(s, R(1), 'too_early');
  tap(s, R(2), 'too_late');
  assert.equal(s.view(PREFS_FILE), null);
  tap(s, R(3), 'too_long');
  tap(s, R(4), 'too_long');
  assert.deepEqual(factLines(s.view(PREFS_FILE)), ['- Declined 2 suggestions as too long (Wed 07:00; Wed 07:00)']);
});

test('two different recommendation ids with identical slot and reason count as two taps', (t) => {
  const s = mk(t);
  assert.equal(tap(s, R(1)).written, true);
  const r2 = tap(s, R(2));
  assert.equal(r2.written, true);
  assert.equal(r2.duplicate, undefined);
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 2);
  assert.equal(r2.promoted, 'Declined 2 suggestions as too early (Wed 07:00; Wed 07:00)');
});

test('a repeat of the same recommendation id is the only duplicate and does not count twice', (t) => {
  const s = mk(t);
  tap(s, R(1));
  const again = tap(s, R(1));
  assert.equal(again.written, true);
  assert.equal(again.duplicate, true);
  assert.equal(again.promoted, null);
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 1);
  assert.equal(s.view(PREFS_FILE), null);
  // even if the repeat claims another reason or slot, the first statement stands
  tap(s, R(1), 'too_late', { hour: 9 });
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 1);
});

test('promotion is recomputed on retry: a failed promotion is repaired by repeating the tap', (t) => {
  let failPrefs = false;
  const s = mk(t, U(1), { writeFile: (p, x) => fs.writeFileSync(p, failPrefs && p.includes('preferences') ? '' : x) });
  tap(s, R(1));
  failPrefs = true;
  const r2 = tap(s, R(2));
  assert.equal(r2.written, true);
  assert.equal(r2.promoted, null);
  assert.equal(r2.promotionFailed, true);
  assert.equal(s.view(PREFS_FILE), null);
  failPrefs = false;
  const retry = tap(s, R(2));
  assert.equal(retry.duplicate, true);
  assert.equal(retry.promoted, 'Declined 2 suggestions as too early (Wed 07:00; Wed 07:00)');
  assert.equal(factLines(s.view(FEEDBACK_FILE)).length, 2);
});

test('failed feedback write returns written:false and a retry is not mistaken for a duplicate', (t) => {
  let bad = true;
  const s = mk(t, U(1), { writeFile: (p, x) => fs.writeFileSync(p, bad ? '' : x) });
  assert.equal(tap(s, R(1)).written, false);
  assert.equal(s.view(FEEDBACK_FILE), null);
  bad = false;
  const r = tap(s, R(1));
  assert.equal(r.written, true);
  assert.equal(r.duplicate, undefined);
});

test('every produced line fits a template, has no advice word, and has a matching source', (t) => {
  const s = mk(t);
  seedProfile(s);
  tap(s, R(1));
  tap(s, R(2), 'too_early', { weekday: 5, hour: 6 });
  tap(s, R(3), 'too_long');
  tap(s, R(4), 'too_long');
  tap(s, R(5), 'not_today');
  assertLintedAndSourced(s);
  changePreference(s, { reason: 'too_early', why: 'schedule_change', now: NOW });
  assertLintedAndSourced(s);
  assert.ok(factLines(s.view(PREFS_FILE)).some((l) => l.includes('At the change on')));
  tap(s, R(6));
  tap(s, R(7));
  assertLintedAndSourced(s);
  forget(s, FEEDBACK_FILE, `Declined 1 run suggested for Wed 07:00 as too early (recommendation ${R(7)})`);
  assertLintedAndSourced(s);
});

test('adversarial input cannot reach storage through any entry point', (t) => {
  const s = mk(t);
  const adversarial = [
    'Heart rate 180 bpm',
    'Run 3 times tomorrow',
    'You will improve by 5%',
    'rest more 2 days',
    '1, 2, 3, 4, 5, 6, 7',
    'run\nWed',
  ];
  for (const a of adversarial) {
    for (const o of [{ activity: a }, { recId: a }, { weekday: a }, { hour: a }, { reason: a }, { now: a }]) {
      assert.equal(tap(s, R(1), 'too_early', o).written, false, `${a} ${JSON.stringify(o)}`);
    }
  }
  tap(s, R(1));
  tap(s, R(2));
  for (const a of adversarial) {
    assert.equal(changePreference(s, { reason: 'too_early', why: a, now: NOW }), false);
    assert.equal(changePreference(s, { reason: a, why: 'other', now: NOW }), false);
  }
  assert.equal(s.view(HISTORY_FILE), null);
  assertLintedAndSourced(s);
  assert.equal(s.readJournal(), null);
});

test('a stop between a tap and its promotion is repaired by the next read', (t) => {
  const { s, ctl } = flaky(t);
  tap(s, R(1));
  ctl.n = 0;
  ctl.k = 2; // the tap is written, the promotion is not
  const r = tap(s, R(2));
  assert.equal(r.written, true);
  assert.equal(r.promotionFailed, true);
  ctl.k = null;
  assert.ok(memoryIndex(s).includes('Declined 2 suggestions as too early')); // no further tap needed
  assert.equal(s.view(PREFS_FILE).includes('[P-too_early]'), true);
});

const SAMPLES = () => ({
  tap: F.tap({ recId: R(1), activity: 'run', weekday: 3, hour: 7, reason: 'too_early' }),
  earlier: F.earlier({ action: 'declined', reason: 'too_early', count: 12 }),
  decline: F.decline({ recId: R(3), activity: 'run', weekday: 5, hour: 6 }),
  accept: F.accept({ recId: R(2), activity: 'walk', weekday: 3, hour: 7 }),
  standing: F.standing({ reason: 'too_early', count: 7, slots: [1, 2, 3, 4, 5].map((h) => ({ weekday: 3, hour: h + 5 })) }),
  change: F.change({ reason: 'too_early', at: '2026-11-18T12:00:00.000Z', count: 2 }),
  history: F.history({ reason: 'too_early', count: 2, at: '2026-11-18T12:00:00.000Z', why: 'other' }),
  daily: F.daily({
    date: '2026-10-01',
    items: [
      { activity: 'Running', minutes: 40 },
      { activity: 'Walking', minutes: 30 },
    ],
  }),
  weekly: F.weekly({ weekStart: '2026-09-07', count: 3, minutes: 120 }),
  profile: F.profile({ perWeek: 3.25, asOf: '2026-11-18', validUntil: '2026-11-19' }),
  mix: F.mix({
    items: [
      { activity: 'Running', count: 6 },
      { activity: 'Walking', count: 4 },
    ],
    asOf: '2026-11-18',
  }),
  coverage: F.coverage({ workoutDays: 5, windowDays: 28, endDate: '2026-11-17' }),
  thin: F.thin({ days: 9, endDate: '2026-11-17' }),
});

test('every template carries its own measurement; digits from dates, ids and times never satisfy it', () => {
  for (const [kind, fact] of Object.entries(SAMPLES())) {
    assert.equal(fact.kind, kind);
    assert.equal(measure(fact.text), kind, `${kind}: ${fact.text}`);
    // take the measurement out: the sentence must no longer fit its template, and must carry no measurement,
    // even though dates, ids and times (digits) are still in it
    const variant = fact.text.replace(MEASURE[kind][1], '');
    assert.notEqual(variant, fact.text, `${kind}: nothing removed`);
    assert.equal(reconstructFact(variant), null, `${kind}: ${variant}`);
    assert.equal(measure(variant), null, `${kind}: ${variant}`);
    if (kind !== 'earlier') assert.match(variant, /\d/, `${kind}: dates, ids or times are still there`);
  }
  // sentences made only of dates and ids are not facts
  for (const bad of [
    'Moved 2 declines as too early to history on 2026-11-18; 0 now counted',
    'Counted at the change on 2026-11-18: 0 declines as too early', // the older wording is gone
    'Declined run suggested for Wed 07:00 as too early (recommendation rec_00000001)',
    'At the change on 2026-11-18T12:00:00.000Z: declines as too early moved to history; new count starts at 0',
    '[daily] 2026-10-01: Running min',
    '[weekly] Week of 2026-09-07: workouts, min',
    '4-week average: workouts per week (as of 2026-11-18, valid until 2026-11-19)',
    'Workouts logged on of the days ending 2026-11-17',
    'Workouts logged on 5 of 28 days', // no end date: the older wording is gone
    'Days of data: 9',
    'Thin history: 9 days of data ending 2026-11-17',
  ])
    assert.equal(reconstructFact(bad), null, bad);
});

// ---------- exactly one valid source per tap ----------
test('a feedback file where a tap has no matching source, or has several, is refused (each broken shape)', (t) => {
  const s = mk(t);
  tap(s, R(1));
  tap(s, R(2));
  const f = path.join(s.dir, 'feedback/recommendations.md');
  const good = fs.readFileSync(f, 'utf8');
  const line1 = good.split('\n').find((l) => l.startsWith(`- [S${R(1)}]`));
  assert.ok(line1);
  /** @type {Record<string, [string, RegExp]>} */
  const shapes = {
    'a tap without a source': [good.replace(`${line1}\n`, ''), /no source/],
    'two sources for one tap': [
      good.replace(line1, `${line1}\n${line1.replace('2026-11-18T12:00:00.000Z', '2026-11-19T12:00:00.000Z')}`),
      /two sources/,
    ],
    'a source naming another reason': [good.replace(line1, line1.replace('excerpt=too_early', 'excerpt=too_late')), /another reason/],
    'a source with no tap': [
      `${good}- [S${R(9)}] type=feedback; ref=recommendation:${R(9)}; observed_at=2026-11-18T12:00:00.000Z; excerpt=too_early\n`,
      /no tap/,
    ],
    'a source with an impossible time': [
      good.replace(line1, line1.replace('2026-11-18T12:00:00.000Z', '2026-13-45T12:00:00.000Z')),
      /constructor/,
    ],
    'a source that is not a tap source': [
      `${good}- [P-too_early] type=feedback; ref=feedback/recommendations.md; observed_at=2026-11-18T12:00:00.000Z\n`,
      /not a tap source/,
    ],
  };
  for (const [name, [text, why]] of Object.entries(shapes)) {
    fs.writeFileSync(f, text);
    assert.throws(
      () => s.view(FEEDBACK_FILE),
      (e) => e instanceof MemoryUnavailableError && why.test(e.message),
      name,
    );
    assert.throws(() => memoryIndex(s), MemoryUnavailableError, name);
    assert.throws(() => tap(s, R(3)), MemoryUnavailableError, name);
  }
  fs.writeFileSync(f, good);
  assert.ok(s.view(FEEDBACK_FILE));
  // the same shapes cannot be written
  const doc = s.read(FEEDBACK_FILE);
  assert.equal(s.replaceFacts(FEEDBACK_FILE, doc.facts, doc.sources.slice(1)), false);
  assert.match(s.lastError, /no source/);
  assert.equal(
    s.replaceFacts(FEEDBACK_FILE, doc.facts, [
      ...doc.sources,
      S.tap({ recId: R(1), reason: 'too_early', at: new Date('2026-11-19T00:00:00Z') }),
    ]),
    false,
  );
  assert.equal(
    s.replaceFacts(FEEDBACK_FILE, doc.facts, [...doc.sources.slice(1), S.tap({ recId: R(1), reason: 'too_late', at: NOW })]),
    false,
  );
  assert.match(s.lastError, /another reason/);
  assert.equal(s.replaceFacts(FEEDBACK_FILE, doc.facts, [...doc.sources, S.tap({ recId: R(9), reason: 'too_early', at: NOW })]), false);
  assert.equal(s.view(FEEDBACK_FILE), good);
  fs.rmSync(f);
  assert.equal(s.create(FEEDBACK_FILE, [doc.facts[0]], []), false);
});

test('a missing observation time is never turned into time zero', () => {
  const t1 = F.tap({ recId: R(1), activity: 'run', weekday: 3, hour: 7, reason: 'too_early' });
  assert.throws(() => tapsOf({ facts: [t1], sources: [] }, 'too_early'), TypeError);
  const ok = tapsOf({ facts: [t1], sources: [S.tap({ recId: R(1), reason: 'too_early', at: NOW })] }, 'too_early');
  assert.equal(ok[0].at, NOW.getTime());
});
