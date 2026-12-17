// The rules behind single facts, on small hand-made histories.
import test from 'node:test';
import assert from 'node:assert/strict';
import { completedFacts } from './helpers/completed-day.mjs';
import { computeFacts as engine, lintFact } from '../src/facts/index.mjs';
import { validateSnapshot } from '../src/contract/index.mjs';
import { find, stripToday, mk, dayList, wk } from './helpers/facts.mjs';

test('hand-checked numbers on a tiny history', () => {
  const summaries = [];
  const workouts = [];
  for (let i = 0; i < 20; i++) {
    const date = new Date(Date.UTC(2026, 9, 1 + i)).toISOString().slice(0, 10);
    summaries.push({ date, restingHeartRate: 50, sleepMinutes: { totalAsleep: 420 } });
    if (i % 2 === 0)
      workouts.push({ activityType: 'Running', start: `${date}T07:00:00-08:00`, end: `${date}T07:30:00-08:00`, durationMin: 30 });
  }
  workouts.push({ activityType: 'Running', start: '2026-10-20T07:00:00-08:00', end: '2026-10-20T07:05:00-08:00', durationMin: 5 }); // too short
  const snap = { exportDate: '2026-10-20T22:00:00-08:00', persona: { key: 't' }, dailySummaries: summaries, workouts };
  const f = completedFacts(snap, '2026-10-20T22:00:00-08:00');
  assert.equal(find(f, 'volume.today').numbers.minutes, 0); // Oct 20 is index 19, odd: no workout; the 5-minute one is not counted
  assert.equal(find(f, 'volume.week').numbers.workouts, 3);
  assert.equal(find(f, 'volume.week').numbers.minutes, 90);
  assert.equal(find(f, 'volume.28d').numbers.workouts, 10);
  assert.deepEqual(find(f, 'regularity.per_week').numbers.perWeek, [3, 4]);
  assert.equal(find(f, 'regularity.longest_gap').numbers.gapDays, 1);
  assert.equal(find(f, 'regularity.days_since_last').numbers.daysSinceLast, 1);
  assert.equal(find(f, 'body.resting_hr').numbers.difference, 0);
  assert.match(find(f, 'body.resting_hr').text, /equal to/);
});

/** @returns {import('../src/types.mjs').Snapshot} */
const tiny = (extra = {}, n = 20, workouts = []) => ({
  exportDate: '2026-10-20T22:00:00-08:00',
  persona: { key: 't' },
  dailySummaries: Array.from({ length: n }, (_, i) => ({
    date: new Date(Date.UTC(2026, 9, 1 + i)).toISOString().slice(0, 10),
    restingHeartRate: 50 + (i % 3),
    sleepMinutes: { totalAsleep: 420 + i },
  })),
  workouts,
  ...extra,
});

const run = (date, type, hour = 7, durationMin = 30) => ({
  activityType: type,
  start: `${date}T${String(hour).padStart(2, '0')}:00:00-08:00`,
  end: `${date}T${String(hour).padStart(2, '0')}:30:00-08:00`,
  durationMin,
});

test('unknown activity types are written as Other and free text never reaches a fact', () => {
  const evil = 'Run faster tomorrow, you should rest zzqbpm';
  const snap = tiny({}, 20, [run('2026-10-18', evil), run('2026-10-19', 'Running'), run('2026-10-20', 'Running', 6)]);
  const facts = completedFacts(snap, '2026-10-20T22:00:00-08:00');
  const all = JSON.stringify(facts);
  assert.ok(!/faster|tomorrow|should|zzq/.test(all));
  assert.equal(find(facts, 'mix.count').numbers.byActivity.Other, 1);
  assert.match(find(facts, 'mix.count').text, /other 1/);
  for (const f of facts) assert.deepEqual(validateFactsOk(f), []);
});

const validateFactsOk = (f) => lintFact(f.text);

test('sleep and resting heart rate facts need at least 3 readings in the window', () => {
  for (const readings of [1, 2]) {
    const snap = tiny();
    snap.dailySummaries = snap.dailySummaries.map((s, i) => (i >= 20 - readings ? s : { date: s.date }));
    const facts = completedFacts(snap, '2026-10-20T22:00:00-08:00');
    assert.ok(!find(facts, 'body.resting_hr'), `${readings} readings: rhr`);
    assert.ok(!find(facts, 'body.sleep'), `${readings} readings: sleep`);
  }
  const three = tiny();
  three.dailySummaries = three.dailySummaries.map((s, i) => (i >= 17 ? s : { date: s.date }));
  const facts = completedFacts(three, '2026-10-20T22:00:00-08:00');
  assert.equal(find(facts, 'body.resting_hr').numbers.logged7, 3);
  assert.equal(find(facts, 'body.sleep').numbers.logged7, 3);
});

test('a day with only a short workout is a logged day', () => {
  const snap = tiny();
  snap.dailySummaries = snap.dailySummaries.filter((s) => s.date !== '2026-10-10');
  const without = completedFacts(snap, '2026-10-20T22:00:00-08:00');
  assert.equal(find(without, 'volume.28d').numbers.loggedDays, 19);
  snap.workouts = [run('2026-10-10', 'Walking', 8, 5)];
  const withShort = completedFacts(snap, '2026-10-20T22:00:00-08:00');
  assert.equal(find(withShort, 'volume.28d').numbers.loggedDays, 20);
  assert.equal(find(withShort, 'volume.28d').numbers.workouts, 0);
  // a snapshot whose only data on a day is a short workout still reaches 14 days of data
  const thin = {
    exportDate: '2026-10-14T20:00:00-08:00',
    persona: { key: 't' },
    dailySummaries: [],
    workouts: Array.from({ length: 14 }, (_, i) => run(`2026-10-${String(1 + i).padStart(2, '0')}`, 'Walking', 8, 5)),
  };
  assert.ok(!find(completedFacts(thin, '2026-10-14T20:00:00-08:00'), 'history.thin'));
});

test('days since the last workout uses the latest local date, also across a time-zone change', () => {
  // A: 2026-11-10 23:30 -08:00 = 07:30Z on 11-11 (later instant, earlier local date).
  // B: 2026-11-11 01:00 -05:00 = 06:00Z on 11-11 (earlier instant, later local date).
  const base = tiny({}, 20, []);
  base.dailySummaries = Array.from({ length: 20 }, (_, i) => ({ date: new Date(Date.UTC(2026, 9, 25 + i)).toISOString().slice(0, 10) }));
  base.workouts = [
    { activityType: 'Running', start: '2026-11-10T23:30:00-08:00', end: '2026-11-11T00:00:00-08:00', durationMin: 30 },
    { activityType: 'Running', start: '2026-11-11T01:00:00-05:00', end: '2026-11-11T01:30:00-05:00', durationMin: 30 },
  ];
  const now = '2026-11-13T12:00:00-05:00';
  for (const order of [base.workouts, [...base.workouts].reverse()]) {
    const f = find(completedFacts({ ...base, workouts: order }, now), 'regularity.days_since_last');
    assert.equal(f.numbers.lastWorkoutDate, '2026-11-11');
    assert.equal(f.numbers.daysSinceLast, 2);
  }
});

test('input order does not change the facts when summaries are identical duplicates', () => {
  const snap = tiny();
  const dup = { ...snap, dailySummaries: [...snap.dailySummaries, { ...snap.dailySummaries[3] }] };
  assert.equal(
    JSON.stringify(completedFacts(dup, '2026-10-20T22:00:00-08:00')),
    JSON.stringify(completedFacts(snap, '2026-10-20T22:00:00-08:00')),
  );
});

test('a workout that has not ended by now is ignored everywhere', () => {
  // the unfinished workout is today's (Oct 20, 21:30 to 22:30); now is 22:00, so the day is in progress
  const snap = tiny({}, 20, [
    run('2026-10-19', 'Running', 7),
    { activityType: 'Running', start: '2026-10-20T21:30:00-08:00', end: '2026-10-20T22:30:00-08:00', durationMin: 60 },
  ]);
  const at = (hhmm) => {
    const n = `2026-10-20T${hhmm}:00-08:00`;
    return engine({ ...snap, exportDate: n }, n, { dayMode: 'in_progress' });
  };
  const f = at('22:00');
  assert.equal(find(f, 'volume.today_so_far').numbers.minutes, 0);
  assert.equal(find(f, 'volume.today_so_far').numbers.workouts, 0);
  assert.equal(find(f, 'volume.28d').numbers.minutes, 30); // Oct 19's workout
  assert.equal(find(f, 'regularity.days_since_last').numbers.daysSinceLast, 0); // measured from the last completed day, Oct 19
  // once it has ended it counts, in the so-far fact only
  const g = at('22:30');
  assert.equal(find(g, 'volume.today_so_far').numbers.minutes, 60);
  assert.equal(JSON.stringify(stripToday(f)), JSON.stringify(stripToday(g)));
  // and at the midnight that ends the day it counts in full
  const m = '2026-10-21T00:00:00-08:00';
  assert.equal(find(engine({ ...snap, exportDate: m }, m), 'volume.today').numbers.minutes, 60);
  // a day that only has an unfinished workout is not made logged by it
  const only = tiny({}, 20, []);
  only.dailySummaries = only.dailySummaries.filter((d) => d.date !== '2026-10-20');
  only.workouts = [snap.workouts[1]];
  const n = '2026-10-20T22:00:00-08:00';
  assert.ok(find(engine({ ...only, exportDate: n }, n, { dayMode: 'in_progress' }), 'volume.today_unlogged'));
});

test('coverage covers workout averages only, and each body fact states its own count', () => {
  const snap = tiny({}, 20, [run('2026-10-18', 'Running'), run('2026-10-12', 'Running')]);
  snap.dailySummaries = snap.dailySummaries.map((d, i) => (i % 2 ? { date: d.date } : d)); // readings on half of the days
  const f = completedFacts(snap, '2026-10-20T22:00:00-08:00');
  assert.match(find(f, 'coverage.28d').text, /the 28-day load average uses 20 days/);
  assert.doesNotMatch(find(f, 'coverage.28d').text, /workout averages|28-day averages/);
  // baselines carry their own windows and counts in their own facts
  assert.notEqual(find(f, 'past.week_vs_avg').numbers.loggedDays, 20);
  assert.match(
    find(f, 'past.week_vs_avg').text,
    new RegExp(`\\(${find(f, 'past.week_vs_avg').numbers.loggedDays} logged days before this week`),
  );
  assert.match(find(f, 'past.today_vs_avg').text, new RegExp(`${find(f, 'past.today_vs_avg').numbers.loggedDays} logged days\\b`));
  assert.match(find(f, 'goal.workouts_per_week').text, /the 28 days before this week/);
  assert.equal(find(f, 'coverage.28d').numbers.loggedDays, 20);
  const sleep = find(f, 'body.sleep');
  const hr = find(f, 'body.resting_hr');
  assert.match(sleep.text, new RegExp(`from ${sleep.numbers.logged7} nights.*from ${sleep.numbers.logged28} nights`));
  assert.match(hr.text, new RegExp(`from ${hr.numbers.logged28} days with a reading`));
  assert.equal(sleep.numbers.logged28, 10);
});

test('duplicates with the same instant but different offsets give identical output in either input order', () => {
  const a = { activityType: 'Running', start: '2026-10-18T23:30:00-08:00', end: '2026-10-19T00:00:00-08:00', durationMin: 30 };
  const b = { activityType: 'Running', start: '2026-10-19T02:30:00-05:00', end: '2026-10-19T03:00:00-05:00', durationMin: 30 };
  assert.equal(Date.parse(a.start), Date.parse(b.start));
  const now = '2026-10-20T22:00:00-08:00';
  const x = JSON.stringify(completedFacts(tiny({}, 20, [a, b]), now));
  const y = JSON.stringify(completedFacts(tiny({}, 20, [b, a]), now));
  assert.equal(x, y);
  assert.equal(find(JSON.parse(x), 'volume.28d').numbers.workouts, 1);
  // also with a third, identical record
  assert.equal(x, JSON.stringify(completedFacts(tiny({}, 20, [b, a, { ...a }]), now)));
});

test('only what was recorded is claimed: an unlogged today is not "0 workouts"', () => {
  // 14 logged days (Oct 1 to 14), then nothing: now is Oct 20.
  const snap = mk(dayList('2026-10-01', 14), [wk('2026-10-05'), wk('2026-10-12')]);
  const f = completedFacts(snap, '2026-10-20T22:00:00-08:00');
  assert.ok(!find(f, 'volume.today'), 'no zero for an unknown day');
  assert.deepEqual(find(f, 'volume.today_unlogged').numbers, { date: '2026-10-20', loggedDays: 0, windowDays: 1 });
  for (const id of [
    'past.today_vs_avg',
    'past.today_rank',
    'past.today_vs_highest',
    'past.week_vs_avg',
    'past.week_rank',
    'load.ratio',
    'goal.workouts_per_week',
  ])
    assert.ok(!find(f, id), id);
  assert.deepEqual(find(f, 'past.week_comparisons_skipped').numbers, { loggedDays: 1, windowDays: 7 }); // Oct 14 only
  const w = find(f, 'volume.week');
  assert.match(w.text, /^Counted in the last 7 days \(.*; workouts of 10 minutes or more\)/);
  assert.equal(w.numbers.unloggedDays, 6);
  assert.equal(w.numbers.loggedDays, 1);
  assert.match(w.text, /on 1 logged day \(6 unlogged days\)/);
  assert.equal(find(f, 'volume.28d').numbers.unloggedDays, 14);
  // the target is not compared with an incomplete week either
  assert.ok(!find(completedFacts({ ...snap, target: { workoutsPerWeek: 4 } }, '2026-10-20T22:00:00-08:00'), 'goal.target_progress'));
});

test('a week with some unlogged days gets the "not stated" fact with the counts, a full week gets the comparisons', () => {
  const all = dayList('2026-10-01', 30); // Oct 1 to Oct 30
  const now = '2026-10-30T22:00:00-08:00';
  const full = completedFacts(mk(all, [wk('2026-10-05'), wk('2026-10-28')]), now);
  assert.ok(find(full, 'past.week_vs_avg') && find(full, 'load.ratio') && find(full, 'goal.workouts_per_week'));
  assert.ok(!find(full, 'past.week_comparisons_skipped'));
  const partial = completedFacts(
    mk(
      all.filter((d) => d !== '2026-10-27' && d !== '2026-10-29'),
      [wk('2026-10-05'), wk('2026-10-28')],
    ),
    now,
  );
  assert.deepEqual(find(partial, 'past.week_comparisons_skipped').numbers, { loggedDays: 5, windowDays: 7 });
  assert.match(find(partial, 'past.week_comparisons_skipped').text, /only 5 of 7 days are logged/);
  assert.equal(find(partial, 'volume.week').numbers.unloggedDays, 2);
  for (const id of ['past.week_vs_avg', 'load.ratio', 'goal.workouts_per_week', 'past.week_rank']) assert.ok(!find(partial, id), id);
});

test('an average needs at least 7 logged days behind it', () => {
  // 14 logged days long ago, then only Oct 28 to 30: the previous 28 days hold 2 logged days, so no average is written.
  const old = dayList('2026-08-01', 14);
  const snap = mk([...old, '2026-10-28', '2026-10-29', '2026-10-30'], [wk('2026-10-30')]);
  const f = completedFacts(snap, '2026-10-30T22:00:00-08:00');
  assert.ok(!find(f, 'past.today_vs_avg'));
  assert.ok(find(f, 'volume.today'));
  // with 7 logged days behind it the average is written
  const seven = mk([...old, ...dayList('2026-10-23', 8)], [wk('2026-10-30')]);
  assert.equal(find(completedFacts(seven, '2026-10-30T22:00:00-08:00'), 'past.today_vs_avg').numbers.loggedDays, 7);
});

test('slots are grouped by the original activity: unrecognised activities never make a slot', () => {
  const dates = dayList('2026-10-01', 28); // Oct 1 to 28; Mondays are Oct 5, 12, 19, 26
  const now = '2026-10-28T22:00:00-08:00';
  const mondays = ['2026-10-12', '2026-10-19', '2026-10-26'];
  const three = completedFacts(
    mk(
      dates,
      mondays.map((d, i) => wk(d, ['Frobnicate', 'Zorbing', 'Quidditch'][i])),
    ),
    now,
  );
  assert.ok(!three.some((f) => f.id.startsWith('regularity.slot.')), 'three different unknown activities');
  assert.ok(find(three, 'regularity.slots_none'));
  // the same unknown activity three times is still never written as a slot
  const same = completedFacts(
    mk(
      dates,
      mondays.map((d) => wk(d, 'Frobnicate')),
    ),
    now,
  );
  assert.ok(!same.some((f) => f.id.startsWith('regularity.slot.')));
  assert.equal(find(same, 'mix.count').numbers.byActivity.Other, 3);
  // a recognised activity is
  const known = completedFacts(
    mk(
      dates,
      mondays.map((d) => wk(d, 'Running')),
    ),
    now,
  );
  assert.ok(find(known, 'regularity.slot.Running.Mon.07'));
});

test('load is effort-weighted only when every counted workout has an effort score (hand-computed)', () => {
  const dates = dayList('2026-11-01', 28); // Nov 1 to 28, all logged
  const now = '2026-11-28T22:00:00-08:00';
  const flows = [
    wk('2026-11-25', 'Running', 7, 30, { effort: 5 }), // 150
    wk('2026-11-27', 'Running', 7, 60, { effort: 8 }), // 480
    wk('2026-11-03', 'Running', 7, 40, { effort: 3 }), // 120 each
    wk('2026-11-10', 'Running', 7, 40, { effort: 3 }),
    wk('2026-11-17', 'Running', 7, 40, { effort: 3 }),
  ];
  // effort: last 7 days 630, last 28 days 990 over 28 logged days -> weekly 990 / 28 * 7 = 247.5 -> ratio 630 / 247.5 = 2.5454...
  const eff = find(completedFacts(mk(dates, flows), now), 'load.ratio');
  assert.equal(eff.numbers.basis, 'effort');
  assert.equal(eff.numbers.load7, 630);
  assert.equal(eff.numbers.averagePerWeek28, 247.5);
  assert.equal(eff.numbers.ratio, 2.55);
  assert.match(
    eff.text,
    /^The effort-weighted 7-day load is 630 effort-minutes, ratio 2\.55 to the 28-day weekly average of 247\.50 effort-minutes/,
  );
  // one counted workout without an effort score: minutes only. Last 7 days 90, 28 days 210 -> weekly 52.5 -> 1.714
  const noEffort = flows.map((w, i) => (i === 2 ? (({ effort, ...rest }) => rest)(w) : w));
  const mins = find(completedFacts(mk(dates, noEffort), now), 'load.ratio');
  assert.equal(mins.numbers.basis, 'minutes');
  assert.equal(mins.numbers.load7, 90);
  assert.equal(mins.numbers.averagePerWeek28, 52.5);
  assert.equal(mins.numbers.ratio, 1.71);
  assert.match(mins.text, /^The minutes-based 7-day load is 90 minutes, ratio 1\.71 to the 28-day weekly average of 52\.50 minutes/);
  // an effort outside 1 to 10, or with more than 2 decimals, is refused
  for (const effort of [11, 0, 5.123])
    assert.throws(
      () =>
        completedFacts(
          mk(
            dates,
            flows.map((w, i) => (i === 0 ? { ...w, effort } : w)),
          ),
          now,
        ),
      /snapshot failed validation: workouts\[\d+\]\.effort/,
      String(effort),
    );
});

test('"equal to" is written only for exactly equal values; tiny differences keep their direction', () => {
  const dates = dayList('2026-10-01', 29); // Oct 1 to 29
  const now = '2026-10-29T22:00:00-08:00';
  const days28 = dates.slice(0, 28);
  // exactly equal: 30 minutes today, 30 minutes on each previous day
  const same = find(
    completedFacts(
      mk(
        dates,
        dates.map((d) => wk(d)),
      ),
      now,
    ),
    'past.today_vs_avg',
  );
  assert.equal(same.numbers.direction, 'equal');
  assert.match(same.text, /ratio 1\.00 to the daily average of 30\.00 minutes over the previous 28 days \(28 logged days, equal\)\.$/);
  // one earlier day is 0.01 minutes longer: the average is 30.00036, today is below it by far less than 0.1 percent
  const nearly = find(
    completedFacts(
      mk(
        dates,
        dates.map((d) => wk(d, 'Running', 7, d === '2026-10-05' ? 30.01 : 30)),
      ),
      now,
    ),
    'past.today_vs_avg',
  );
  assert.equal(nearly.numbers.direction, 'below');
  assert.match(
    nearly.text,
    /ratio 1\.00 to the daily average of 30\.00 minutes over the previous 28 days \(28 logged days, less than 0\.1% below\)\.$/,
  );
  assert.equal(nearly.numbers.percent, 0);
  assert.doesNotMatch(nearly.text, /equal to/);
  // sleep: the 7-day average is 0.0003 h under the 28-day average
  const snap = mk(dates, []);
  snap.dailySummaries = snap.dailySummaries.map((s) => (s.date === '2026-10-02' ? { ...s, sleepMinutes: { totalAsleep: 420.5 } } : s));
  const sleep = find(completedFacts(snap, now), 'body.sleep');
  assert.equal(sleep.numbers.direction, 'below');
  assert.match(sleep.text, /less than 0\.01 h below the 28-day average/);
  assert.doesNotMatch(sleep.text, /equal to/);
  // resting heart rate: exactly equal stays "equal to"
  assert.match(find(completedFacts(snap, now), 'body.resting_hr').text, /equal to the 28-day average/);
  assert.ok(days28.length === 28);
});

test("computeFacts refuses conflicting daily summaries, in either order, with the contract's fixed text", () => {
  const dates = dayList('2026-10-01', 20);
  const snap = mk(dates, []);
  const a = { date: '2026-10-19', restingHeartRate: 90, sleepMinutes: { totalAsleep: 300 } };
  const b = { date: '2026-10-19', restingHeartRate: 40, sleepMinutes: { totalAsleep: 500 } };
  const without = snap.dailySummaries.filter((d) => d.date !== '2026-10-19');
  const now = '2026-10-20T22:00:00-08:00';
  for (const list of [
    [a, b],
    [b, a],
  ]) {
    assert.throws(
      () => engine({ ...snap, dailySummaries: [...without, ...list], exportDate: now }, now),
      (/** @type {Error} */ e) =>
        e.message.startsWith('snapshot failed validation: ') &&
        e.message.includes('conflicts with another summary for the same date') &&
        !/\b(90|40|300|500)\b/.test(e.message),
    );
  }
  // identical duplicates are fine and change nothing
  const x = engine({ ...snap, dailySummaries: [...without, a, { ...a }], exportDate: now }, now);
  assert.equal(JSON.stringify(x), JSON.stringify(engine({ ...snap, dailySummaries: [...without, a], exportDate: now }, now)));
});

test('the coverage sentence is written only when the 28-day load average is written', () => {
  const dates = dayList('2026-10-01', 30);
  const now = '2026-10-30T22:00:00-08:00';
  // load average written: complete week, workouts exist
  const withLoad = completedFacts(mk(dates, [wk('2026-10-05'), wk('2026-10-28')]), now);
  assert.ok(find(withLoad, 'load.ratio'));
  assert.equal(find(withLoad, 'coverage.28d').numbers.loggedDays, 28);
  assert.equal(withLoad[0].id, 'coverage.28d');
  // no counted workout in the window: no load average, so no coverage sentence
  const none = completedFacts(mk(dates, []), now);
  assert.ok(!find(none, 'load.ratio'));
  assert.ok(!find(none, 'coverage.28d'));
  // incomplete current week: no load average, so no coverage sentence (the counts stay in the volume facts)
  const partial = completedFacts(
    mk(
      dates.filter((d) => d !== '2026-10-29'),
      [wk('2026-10-05')],
    ),
    now,
  );
  assert.ok(!find(partial, 'load.ratio'));
  assert.ok(!find(partial, 'coverage.28d'));
  assert.equal(find(partial, 'volume.28d').numbers.unloggedDays, 1);
});

test('otherwise identical workouts with different effort scores: rejected by the validator, and the engine ignores input order', () => {
  const dates = dayList('2026-10-01', 30);
  const now = '2026-10-30T22:00:00-08:00';
  const a = wk('2026-10-28', 'Running', 7, 60, { effort: 1 });
  const b = wk('2026-10-28', 'Running', 7, 60, { effort: 10 });
  const base = mk(dates, [wk('2026-10-05', 'Running', 7, 60, { effort: 5 })]);
  for (const order of [
    [a, b],
    [b, a],
  ]) {
    const snap = { ...base, workouts: [...base.workouts, ...order] };
    const v = validateSnapshot(snap);
    assert.equal(v.ok, false);
    assert.match(v.errors.join(' '), /different effort/);
  }
  // identical repeats, and a repeat with the same effort, are accepted
  assert.equal(validateSnapshot({ ...base, workouts: [...base.workouts, a, { ...a }] }).ok, true);
  // one with an effort and one without is also a conflict
  const { effort, ...noEffort } = a;
  assert.equal(validateSnapshot({ ...base, workouts: [...base.workouts, a, noEffort] }).ok, false);
  // a different duration is not this conflict (the longest repeat is kept)
  assert.equal(validateSnapshot({ ...base, workouts: [...base.workouts, a, { ...b, durationMin: 61 }] }).ok, true);
  // the engine refuses them too, in both orders
  for (const order of [
    [a, b],
    [b, a],
  ])
    assert.throws(
      () => engine({ ...base, exportDate: now, workouts: [...base.workouts, ...order] }, now),
      (/** @type {Error} */ e) => e.message.startsWith('snapshot failed validation: ') && e.message.includes('different effort'),
    );
});

test("look-back: with an export later than now, the unfinished day's summary (it may hold later data) is not used", () => {
  const dates = dayList('2026-10-01', 20); // Oct 1 to 20
  const now = '2026-10-20T12:00:00-08:00';
  const base = mk(dates, [wk('2026-10-05'), wk('2026-10-19')]);
  const later = { ...base, exportDate: '2026-10-20T23:00:00-08:00' };
  const atNow = { ...base, exportDate: now };
  const fl = engine(later, now, { dayMode: 'in_progress' });
  const fa = engine(atNow, now, { dayMode: 'in_progress' });
  assert.ok(find(fl, 'volume.today_unlogged'), 'a later export may hold data from after now');
  assert.ok(find(fa, 'volume.today_so_far'), 'an export at or before now is used');
  assert.ok(
    find(completedFacts({ ...base, exportDate: '2026-10-20T12:00:00-08:00' }, now, { dayMode: 'in_progress' }), 'volume.today_so_far'),
  );
  // a look-back uses only summaries dated before the last day the facts describe (Oct 19 here): it equals the same snapshot without Oct 19's and Oct 20's summaries
  const trimmed = { ...base, exportDate: now, dailySummaries: base.dailySummaries.filter((d) => d.date < '2026-10-19') };
  assert.equal(JSON.stringify(fl), JSON.stringify(engine(trimmed, now, { dayMode: 'in_progress' })));
  // a look-back at the midnight roll: the ended day's summary may have been updated after now, so it is not used
  // (the facts equal those of a snapshot without it); with an export at or before now it is used
  const m = '2026-10-21T00:00:00-08:00';
  const noEnded = { ...base, exportDate: m, dailySummaries: base.dailySummaries.filter((d) => d.date !== '2026-10-20') };
  assert.equal(JSON.stringify(engine({ ...base, exportDate: '2026-10-21T00:30:00-08:00' }, m)), JSON.stringify(engine(noEnded, m)));
  assert.ok(find(engine({ ...base, exportDate: m }, m), 'volume.today'));
  assert.ok(find(engine({ ...base, exportDate: '2026-10-21T00:30:00-08:00' }, m), 'volume.today_unlogged'));
});

test('days since the last workout searches only the last 28 days', () => {
  const dates = dayList('2026-09-01', 60); // Sept 1 to Oct 30
  const now = '2026-10-30T22:00:00-08:00';
  const f = completedFacts(mk(dates, [wk('2026-09-05')]), now);
  const last = find(f, 'regularity.days_since_last');
  assert.equal(last.text, 'No counted workout in the last 28 days as of 2026-10-30: 0 workouts.');
  assert.equal(last.window, '28d');
  assert.deepEqual(last.numbers, { asOf: '2026-10-30', daysSinceLast: null, lastWorkoutDate: null, workouts28: 0 });
  // a workout exactly 27 days back is found, 28 days back is not
  assert.equal(find(completedFacts(mk(dates, [wk('2026-10-03')]), now), 'regularity.days_since_last').numbers.daysSinceLast, 27);
  assert.equal(find(completedFacts(mk(dates, [wk('2026-10-02')]), now), 'regularity.days_since_last').numbers.daysSinceLast, null);
});

test('a target is shown as it is used: at most 2 decimals, and the engine never prints a tiny target as 0', () => {
  const dates = dayList('2026-10-01', 30);
  const now = '2026-10-30T22:00:00-08:00';
  const base = mk(dates, [wk('2026-10-28'), wk('2026-10-29')]);
  for (const bad of [0.001, 4.567])
    assert.throws(() => completedFacts({ ...base, target: { workoutsPerWeek: bad } }, now), /snapshot failed validation: target/);
  const t = find(completedFacts({ ...base, target: { workoutsPerWeek: 4.57 } }, now), 'goal.target_progress');
  assert.equal(t.numbers.target, 4.57);
  assert.equal(t.numbers.percentOfTarget, Math.round((2 / 4.57) * 1000) / 10);
  for (const bad of [0.001, 0, -1, 4.567, 1 / 3, NaN])
    assert.equal(validateSnapshot({ ...base, target: { workoutsPerWeek: bad } }).ok, false, String(bad));
  for (const good of [4, 4.5, 4.25, 0.01, 2.1])
    assert.equal(validateSnapshot({ ...base, target: { workoutsPerWeek: good } }).ok, true, String(good));
});

test('a fixed slot is stated as an hour range, because the workouts did not start on the hour', () => {
  const dates = dayList('2026-10-01', 28);
  const now = '2026-10-28T22:00:00-08:00';
  const at = (date, hhmm) => ({
    activityType: 'Running',
    start: `${date}T${hhmm}:00-08:00`,
    end: `${date}T${hhmm.slice(0, 2)}:59:00-08:00`,
    durationMin: 30,
  });
  const f = completedFacts(mk(dates, [at('2026-10-12', '07:10'), at('2026-10-19', '07:45'), at('2026-10-26', '07:30')]), now);
  const slot = find(f, 'regularity.slot.Running.Mon.07');
  assert.equal(slot.text, 'Fixed slot among recognised activities: running on Mon between 07:00 and 08:00, in 3 of the last 4 weeks.');
  assert.doesNotMatch(slot.text, /at 07:00/);
  assert.equal(slot.numbers.hourEnd, 8);
  const late = completedFacts(
    mk(
      dates,
      ['2026-10-12', '2026-10-19', '2026-10-26'].map((d) => at(d, '23:15')),
    ),
    now,
  );
  const l = find(late, 'regularity.slot.Running.Mon.23');
  assert.equal(
    l.text,
    'Fixed slot among recognised activities: running on Mon between 23:00 and 00:00 the next day, in 3 of the last 4 weeks.',
  );
  assert.doesNotMatch(l.text, /24:00/);
  assert.equal(l.numbers.hourEnd, 0);
  assert.equal(l.numbers.endsNextDay, true);
  assert.equal(slot.numbers.endsNextDay, false);
  assert.equal(lintFact(l.text, { id: l.id }).length, 0);
  assert.equal(lintFact(slot.text, { id: slot.id }).length, 0);
});

test('days since the last workout speaks only of counted workouts (10 minutes or more)', () => {
  const dates = dayList('2026-10-01', 30);
  const now = '2026-10-30T22:00:00-08:00';
  // a 5-minute workout today does not count; the last counted workout was Oct 27
  const f = find(completedFacts(mk(dates, [wk('2026-10-27'), wk('2026-10-30', 'Walking', 8, 5)]), now), 'regularity.days_since_last');
  assert.equal(f.numbers.daysSinceLast, 3);
  assert.equal(
    f.text,
    'Days since the last counted workout (10 minutes or more) as of 2026-10-30: 3 (2026-10-27); 1 counted workout in the last 28 days.',
  );
  assert.doesNotMatch(f.text, /recorded/);
  assert.equal(lintFact(f.text, { id: f.id }).length, 0);
  assert.ok(
    lintFact('Days since the last recorded workout: 1 (2026-10-29); 1 recorded workout in the last 28 days.', { id: f.id }).length > 0,
  );
});

test('every workout-counting sentence says "counted ... (10 minutes or more)" and none says "recorded workout"', () => {
  const dates = dayList('2026-10-01', 30);
  const now = '2026-10-30T22:00:00-08:00';
  const withWork = completedFacts(mk(dates, [wk('2026-10-27'), wk('2026-10-30', 'Walking', 8, 5)]), now);
  const none = completedFacts(mk(dates, []), now);
  for (const facts of [withWork, none]) {
    for (const f of facts) assert.doesNotMatch(f.text, /recorded workout/i, f.id);
  }
  for (const id of ['volume.week', 'volume.28d', 'regularity.per_week', 'mix.count', 'mix.median_length', 'mix.start_bands']) {
    assert.match(find(withWork, id).text, /(Counted|counted) .*10 minutes or more/, id);
  }
  assert.equal(find(none, 'mix.count').text, 'No counted workouts (10 minutes or more) by activity in the last 28 days (0 workouts).');
  assert.ok(lintFact('Recorded workouts by activity in the last 28 days: running 3.', { id: 'mix.count' }).length > 0);
});

test('an unrecognised activity that repeats does not turn the zero-slot sentence into a false claim', () => {
  const dates = dayList('2026-10-01', 28);
  const now = '2026-10-28T22:00:00-08:00';
  const f = completedFacts(
    mk(
      dates,
      ['2026-10-12', '2026-10-19', '2026-10-26'].map((d) => wk(d, 'Frobnicate')),
    ),
    now,
  );
  const none = find(f, 'regularity.slots_none');
  assert.equal(none.text, 'Fixed slots among recognised activities (same activity, weekday and hour in 3 of the last 4 weeks) found: 0.');
  assert.match(none.text, /among recognised activities/);
  assert.equal(lintFact(none.text, { id: none.id }).length, 0);
  assert.ok(lintFact('Fixed slots (same activity, weekday and hour in 3 of the last 4 weeks) found: 0.', { id: none.id }).length > 0);
});

test('a stretch of days with only short workouts is a stretch "without a counted workout", and the sentence says so', () => {
  const dates = dayList('2026-10-01', 30);
  const now = '2026-10-30T22:00:00-08:00';
  const shorts = dayList('2026-10-20', 11).map((d) => wk(d, 'Walking', 8, 5)); // Oct 20 to 30, 5 minutes each
  const f = find(completedFacts(mk(dates, [wk('2026-10-10'), ...shorts]), now), 'regularity.longest_gap');
  assert.match(f.text, /^Longest stretch of logged days without a counted workout \(10 minutes or more\) in the last 28 days: 20 days /);
  assert.equal(f.numbers.gapDays, 20); // Oct 11 to 30
  assert.doesNotMatch(f.text, /without a workout/);
  const v = find(completedFacts(mk(dates, shorts), now), 'volume.week');
  assert.equal(v.numbers.shortWorkouts, 7);
  assert.match(v.text, /, 7 under 10 minutes not counted\.$/);
  assert.match(
    find(completedFacts(mk(dates, shorts), now), 'volume.today').text,
    /^On 2026-10-30: 0 counted workouts \(10 minutes or more\) and 0 workout minutes, 1 under 10 minutes not counted\.$/,
  );
});
