// Which day the facts describe, and how comparisons, activities and minutes are worded.
import test from 'node:test';
import assert from 'node:assert/strict';
import { completedFacts } from './helpers/completed-day.mjs';
import { computeFacts as engine, lintFact } from '../src/facts/index.mjs';
import { generateScenario } from '../src/scenarios/generate.mjs';
import { TODAY_COMPARISONS, stripToday, find, mk, dayList, wk } from './helpers/facts.mjs';
import { wrong } from './helpers/wrong.mjs';

test('in_progress: a refresh at any hour of the day never writes a comparison, rank or percentage for today', () => {
  const { snapshot } = generateScenario('steady', 3); // the last day (Wed 2026-11-18) has a workout 07:00 to about 07:40
  const day = '2026-11-18';
  let previous = null;
  for (let h = 0; h < 24; h++) {
    for (const mm of ['00', '30', '59']) {
      const now = `${day}T${String(h).padStart(2, '0')}:${mm}:00-08:00`;
      const facts = completedFacts({ ...snapshot, exportDate: now }, now, { dayMode: 'in_progress' });
      const ids = facts.map((f) => f.id);
      for (const id of [...TODAY_COMPARISONS, 'volume.today']) assert.ok(!ids.includes(id), `${now} writes ${id}`);
      const today = facts.filter((f) => f.id === 'volume.today_so_far' || f.id === 'volume.today_unlogged');
      assert.equal(today.length, 1, now);
      assert.doesNotMatch(today[0].text, /ratio|%|above|below|average|rank/i, now);
      if (today[0].id === 'volume.today_so_far') {
        assert.match(
          today[0].text,
          /^So far today \(2026-11-18\): \d+ counted workouts? \(10 minutes or more\) and [\d.]+ workout minutes, day not finished/,
        );
        assert.equal(today[0].numbers.dayFinished, false);
        assert.equal(today[0].numbers.workouts, now >= `${day}T07:50` ? 1 : 0); // the workout counts once it has ended
      }
      // every other fact uses completed days only: identical at every hour, whatever happened today
      const rest = JSON.stringify(stripToday(facts));
      if (previous !== null) assert.equal(rest, previous, now);
      previous = rest;
      // and no fact text anywhere compares today
      for (const f of facts) assert.doesNotMatch(f.text, /\b2026-11-18\b.*(ratio|%)/, `${now} ${f.id}`);
    }
  }
  // a Date for now gives the same
  const n = '2026-11-18T12:00:00-08:00';
  assert.equal(
    JSON.stringify(completedFacts({ ...snapshot, exportDate: n }, new Date(Date.parse(n)), { dayMode: 'in_progress' })),
    JSON.stringify(completedFacts({ ...snapshot, exportDate: n }, n, { dayMode: 'in_progress' })),
  );
});

test('in_progress: the other facts equal the midnight roll of the day before', () => {
  const { snapshot } = generateScenario('steady', 3);
  const midnight = '2026-11-18T00:00:00-08:00'; // ends 2026-11-17
  const roll = completedFacts({ ...snapshot, exportDate: midnight }, midnight); // completed (default)
  const refresh = completedFacts({ ...snapshot, exportDate: '2026-11-18T15:00:00-08:00' }, '2026-11-18T15:00:00-08:00', {
    dayMode: 'in_progress',
  });
  assert.equal(JSON.stringify(stripToday(roll)), JSON.stringify(stripToday(refresh)));
  assert.equal(find(roll, 'volume.today').numbers.date, '2026-11-17'); // the day that just ended
  assert.match(find(roll, 'volume.today').text, /^On 2026-11-17: /);
  assert.ok(find(roll, 'past.today_vs_avg'), 'the completed day is compared');
});

test('completed (default): now at the local midnight describes the day that just ended, also when the export is later', () => {
  const { snapshot } = generateScenario('steady', 3);
  const midnight = '2026-11-19T00:00:00-08:00'; // ends 2026-11-18
  const atEnd = completedFacts({ ...snapshot, exportDate: '2026-11-18T23:59:59-08:00' }, '2026-11-18T23:59:59-08:00');
  const roll = completedFacts({ ...snapshot, exportDate: midnight }, midnight);
  assert.equal(JSON.stringify(roll), JSON.stringify(atEnd));
  const lateExport = completedFacts({ ...snapshot, exportDate: '2026-11-19T00:30:00-08:00' }, midnight);
  // a later export is a look-back: the ended day's summary may have changed after now, so it is not used
  const noEnded = { ...snapshot, exportDate: midnight, dailySummaries: snapshot.dailySummaries.filter((d) => d.date !== '2026-11-18') };
  assert.equal(JSON.stringify(lateExport), JSON.stringify(completedFacts(noEnded, midnight)));
  assert.equal(
    JSON.stringify(completedFacts({ ...snapshot, exportDate: midnight }, midnight, { dayMode: 'completed' })),
    JSON.stringify(roll),
  );
  assert.equal(find(roll, 'volume.today').numbers.date, '2026-11-18');
  // not exactly midnight: the day containing now
  assert.equal(
    find(completedFacts({ ...snapshot, exportDate: '2026-11-18T00:00:01-08:00' }, '2026-11-18T00:00:01-08:00'), 'volume.today').numbers
      .date,
    '2026-11-18',
  );
});

test('dayMode: auto (the default) reads a local midnight as the roll of the day that ended, any other time as an unfinished day', () => {
  const { snapshot } = generateScenario('steady', 3);
  const day = '2026-11-18';
  const next = '2026-11-19';
  const run = (now, opts) => engine({ ...snapshot, exportDate: now }, now, opts);
  const ids = (f) => f.map((x) => x.id);
  const midnight = run(`${next}T00:00:00-08:00`);
  assert.ok(ids(midnight).includes('volume.today') && ids(midnight).includes('past.today_vs_avg'));
  assert.equal(find(midnight, 'volume.today').numbers.date, day);
  assert.equal(JSON.stringify(midnight), JSON.stringify(run(`${next}T00:00:00-08:00`, { dayMode: 'auto' })));
  assert.equal(JSON.stringify(midnight), JSON.stringify(run(`${next}T00:00:00-08:00`, { dayMode: 'completed' })));
  assert.equal(JSON.stringify(run(`${next}T00:00:00.000-08:00`)), JSON.stringify(midnight));
  // at any other time the day is in progress: no completed-day facts, no comparison for it
  for (const t of ['00:00:01', '00:00:00.5', '00:01:00', '03:30:00', '12:00:00', '17:45:10', '23:59:59']) {
    const now = `${day}T${t}-08:00`;
    const f = run(now);
    assert.equal(JSON.stringify(f), JSON.stringify(run(now, { dayMode: 'in_progress' })), t);
    assert.equal(JSON.stringify(f), JSON.stringify(run(now, { dayMode: 'auto' })), t);
    for (const id of ['volume.today', ...TODAY_COMPARISONS]) assert.ok(!ids(f).includes(id), `${t} ${id}`);
    assert.ok(ids(f).includes('volume.today_so_far') || ids(f).includes('volume.today_unlogged'), t);
    assert.ok(
      f.every((x) => !/On 2026-11-18:/.test(x.text)),
      t,
    );
  }
  // a Date is read in the offset of exportDate: -08:00 midnight is 08:00Z
  const d = new Date('2026-11-19T08:00:00Z');
  assert.equal(JSON.stringify(engine({ ...snapshot, exportDate: '2026-11-19T00:00:00-08:00' }, d)), JSON.stringify(midnight));
  // midnight in another offset: only the offset the timestamps carry counts
  assert.ok(find(engine({ ...snapshot, exportDate: '2026-11-19T00:00:00+05:30' }, '2026-11-19T00:00:00+05:30'), 'volume.today'));
  assert.ok(!find(engine({ ...snapshot, exportDate: '2026-11-19T08:00:00Z' }, '2026-11-19T08:00:00Z'), 'volume.today'));
});

test('dayMode: an explicit completed needs a local midnight, and other values are refused with fixed texts', () => {
  const { snapshot, now } = generateScenario('steady', 1); // 21:00, not a midnight
  for (const t of ['2026-11-18T21:00:00-08:00', '2026-11-18T00:00:01-08:00', '2026-11-18T12:00:00Z', '2026-11-18T23:59:59-08:00']) {
    assert.throws(
      () => engine({ ...snapshot, exportDate: t }, t, { dayMode: 'completed' }),
      (/** @type {Error} */ e) => e.message === 'dayMode completed needs now to be a local midnight',
      t,
    );
  }
  assert.throws(
    () => engine(snapshot, new Date(Date.parse(now)), { dayMode: 'completed' }),
    (/** @type {Error} */ e) => e.message === 'dayMode completed needs now to be a local midnight',
  );
  for (const bad of ['live', '', 'Completed', 1, null])
    assert.throws(
      () => engine(snapshot, now, { dayMode: wrong(bad) }),
      (/** @type {Error} */ e) => e.message === 'dayMode must be auto, completed or in_progress',
      String(bad),
    );
  engine(snapshot, now, { dayMode: 'in_progress' });
  engine(snapshot, now, { dayMode: 'auto' });
  engine({ ...snapshot, exportDate: '2026-11-19T00:00:00-08:00' }, '2026-11-19T00:00:00-08:00', { dayMode: 'completed' });
});

// ---- B: wording of comparisons ---------------------------------------------------------------------------------

test('comparison wording: both numbers and the ratio; a percentage only for a non-zero value with a ratio from 0.1 to 10', () => {
  const dates = dayList('2026-10-01', 29); // Oct 1 to 29; the compared day is Oct 29
  const now = '2026-10-29T22:00:00-08:00';
  const text = (todayMin, prevMin = 30) => {
    const work = dates.slice(0, 28).map((d) => wk(d, 'Running', 7, prevMin));
    if (todayMin > 0) work.push(wk('2026-10-29', 'Running', 7, todayMin));
    return find(completedFacts(mk(dates, work), now), 'past.today_vs_avg');
  };
  assert.equal(
    text(0).text,
    '0 workout minutes on 2026-10-29; the daily average over the previous 28 days is 30.00 minutes (ratio 0, 28 logged days).',
  );
  assert.equal(text(0).numbers.percent, null);
  assert.equal(
    text(35.4).text,
    '35.4 workout minutes on 2026-10-29, ratio 1.18 to the daily average of 30.00 minutes over the previous 28 days (28 logged days, 18.0% above).',
  );
  assert.equal(text(35.4).numbers.percent, 18);
  assert.equal(
    text(30).text,
    '30 workout minutes on 2026-10-29, ratio 1.00 to the daily average of 30.00 minutes over the previous 28 days (28 logged days, equal).',
  );
  // above 10: ratio only
  assert.equal(
    text(400).text,
    '400 workout minutes on 2026-10-29, ratio 13.33 to the daily average of 30.00 minutes over the previous 28 days (28 logged days).',
  );
  assert.equal(text(400).numbers.percent, null);
  // exactly 10 and exactly 0.1 still get a percentage
  assert.match(text(300).text, /ratio 10\.00 to .*\(28 logged days, 900\.0% above\)\.$/);
  assert.match(text(10, 100).text, /ratio 0\.10 to .*\(28 logged days, 90\.0% below\)\.$/);
  // below 0.1: ratio only
  assert.equal(
    text(10, 150).text,
    '10 workout minutes on 2026-10-29, ratio 0.07 to the daily average of 150.00 minutes over the previous 28 days (28 logged days).',
  );
  // the baseline is 0: no ratio, and nothing is divided
  const base0 = find(completedFacts(mk(dates, [wk('2026-10-29', 'Running', 7, 30)]), now), 'past.today_vs_avg');
  assert.equal(
    base0.text,
    '30 workout minutes on 2026-10-29; the daily average over the previous 28 days is 0.00 minutes, so the ratio is not defined (28 logged days).',
  );
  assert.equal(base0.numbers.ratio, null);
  assert.equal(base0.numbers.percent, null);
  // 0 against 0
  assert.match(find(completedFacts(mk(dates, []), now), 'past.today_vs_avg')?.text ?? 'none', /^none$|so the ratio is not defined/);
});

test('comparison wording for the week and for load follows the same rule', () => {
  const dates = dayList('2026-10-01', 30);
  const now = '2026-10-30T22:00:00-08:00';
  // an earlier week of 60 minutes a day, then a week with nothing counted
  const base = dates.slice(0, 23).map((d) => wk(d, 'Running', 7, 60));
  const missed = find(completedFacts(mk(dates, base), now), 'past.week_vs_avg');
  assert.match(
    missed.text,
    /^0 workout minutes in the last 7 days; the 4-week average is [\d.]+ minutes per week \(ratio 0, \d+ logged days before this week\)\.$/,
  );
  assert.equal(
    find(completedFacts(mk(dates, base), now), 'load.ratio').text.match(
      /^The minutes-based 7-day load is 0 minutes, ratio 0 to the 28-day weekly average of [\d.]+ minutes \(\d+ logged days\)\.$/,
    ) !== null,
    true,
  );
  // a normal week: ratio and percentage
  const steady = dates.map((d) => wk(d, 'Running', 7, 60));
  const t = find(completedFacts(mk(dates, steady), now), 'past.week_vs_avg').text;
  assert.match(
    t,
    /^420 workout minutes in the last 7 days, ratio 1\.00 to the 4-week average of 420\.00 minutes per week \(\d+ logged days before this week, equal\)\.$/,
  );
  assert.match(
    find(completedFacts(mk(dates, steady), now), 'load.ratio').text,
    /ratio 1\.00 to the 28-day weekly average of 420\.00 minutes \(28 logged days, equal\)\.$/,
  );
  // a week more than 10 times the baseline: ratio only
  const spike = [wk('2026-10-05', 'Running', 7, 10), ...dayList('2026-10-24', 7).map((d) => wk(d, 'Running', 7, 120))];
  const wsp = find(completedFacts(mk(dates, spike), now), 'past.week_vs_avg');
  assert.ok(wsp.numbers.ratio > 10);
  assert.equal(wsp.numbers.percent, null);
  assert.doesNotMatch(wsp.text, /%/);
});

// ---- C: shorter activity names in sentences ----------------------------------------------------------------------

test('sentences say "strength training"; canonical names stay in numbers; colliding labels keep the longer names', () => {
  const dates = dayList('2026-10-01', 28);
  const now = '2026-10-28T22:00:00-08:00';
  const one = completedFacts(
    mk(
      dates,
      ['2026-10-12', '2026-10-19', '2026-10-26', '2026-10-20'].map((d, i) => wk(d, i < 3 ? 'TraditionalStrengthTraining' : 'Running')),
    ),
    now,
  );
  assert.match(find(one, 'mix.count').text, /: strength training 3, running 1\.$/);
  assert.deepEqual(find(one, 'mix.count').numbers.byActivity, { TraditionalStrengthTraining: 3, Running: 1 });
  assert.match(find(one, 'mix.median_length').text, /strength training 30 min, running 30 min\.$/);
  assert.deepEqual(Object.keys(find(one, 'mix.median_length').numbers.medianMinutesByActivity), ['TraditionalStrengthTraining', 'Running']);
  const slot = find(one, 'regularity.slot.TraditionalStrengthTraining.Mon.07');
  assert.match(slot.text, /^Fixed slot among recognised activities: strength training on Mon between 07:00 and 08:00/);
  assert.equal(slot.numbers.activityType, 'TraditionalStrengthTraining');
  assert.doesNotMatch(JSON.stringify(one.map((f) => f.text)), /traditional|functional/);
  // functional alone gets the same label
  const fn = completedFacts(mk(dates, [wk('2026-10-12', 'FunctionalStrengthTraining')]), now);
  assert.match(find(fn, 'mix.count').text, /: strength training 1\.$/);
  // both in one sentence: two canonical names must not collapse into one label
  const both = completedFacts(
    mk(dates, [
      wk('2026-10-12', 'TraditionalStrengthTraining'),
      wk('2026-10-13', 'FunctionalStrengthTraining'),
      wk('2026-10-14', 'FunctionalStrengthTraining'),
    ]),
    now,
  );
  const txt = find(both, 'mix.count').text;
  assert.match(txt, /: functional strength training 2, traditional strength training 1\.$/);
  assert.doesNotMatch(txt, /(: |, )strength training \d/);
  assert.match(find(both, 'mix.median_length').text, /functional strength training 30 min, traditional strength training 30 min\.$/);
  assert.equal(lintFact(txt, { id: 'mix.count' }).length, 0);
  // a colliding pair does not change the label of a third activity in the same sentence
  const three = completedFacts(
    mk(dates, [
      wk('2026-10-12', 'TraditionalStrengthTraining'),
      wk('2026-10-13', 'FunctionalStrengthTraining'),
      wk('2026-10-14', 'Running'),
    ]),
    now,
  );
  assert.match(find(three, 'mix.count').text, /traditional strength training 1.*functional strength training 1.*running 1|running 1.*/);
});

test('minutes are exact in numbers and shown with at most 2 decimals, trailing zeros trimmed', () => {
  const dates = dayList('2026-10-01', 30);
  const now = '2026-10-30T22:00:00-08:00';
  const w = (d, min, hour = 7) => ({
    activityType: 'Running',
    start: `${d}T${String(hour).padStart(2, '0')}:00:00-08:00`,
    end: `${d}T${String(hour).padStart(2, '0')}:59:00-08:00`,
    durationMin: min,
  });
  const one = completedFacts(mk(dates, [w('2026-10-30', 10.04)]), now);
  assert.equal(find(one, 'volume.today').numbers.minutes, 10.04);
  assert.match(find(one, 'volume.today').text, /and 10\.04 workout minutes\.$/);
  assert.equal(find(one, 'volume.week').numbers.minutes, 10.04);
  assert.match(find(one, 'volume.28d').text, /10\.04 workout minutes/);
  assert.equal(find(one, 'past.today_vs_avg').numbers.minutes, 10.04);
  assert.match(find(one, 'past.today_vs_avg').text, /^10\.04 workout minutes on 2026-10-30/);
  assert.equal(find(one, 'mix.median_length').numbers.medianMinutesByActivity.Running, 10.04);
  assert.match(find(one, 'mix.median_length').text, /running 10\.04 min/);
  // a day of three such workouts: the sum is exact (30.12), not 30.1 and not float noise
  const three = completedFacts(mk(dates, [w('2026-10-30', 10.04, 6), w('2026-10-30', 10.04, 8), w('2026-10-30', 10.04, 10)]), now);
  assert.equal(find(three, 'volume.today').numbers.minutes, 30.12);
  assert.equal(find(three, 'volume.today').numbers.workouts, 3);
  assert.match(find(three, 'volume.today').text, /3 counted workouts \(10 minutes or more\) and 30\.12 workout minutes\.$/);
  assert.equal(find(three, 'volume.28d').numbers.minutes, 30.12);
  // float noise is removed from exact sums: 10.1 + 10.2 + 10.3 is 30.6, not 30.599999999999998
  const noise = completedFacts(mk(dates, [w('2026-10-30', 10.1, 6), w('2026-10-30', 10.2, 8), w('2026-10-30', 10.3, 10)]), now);
  assert.equal(find(noise, 'volume.today').numbers.minutes, 30.6);
  // display: 54.4, 10, 54.43 (third decimal rounded for display only; numbers stay exact)
  assert.match(find(completedFacts(mk(dates, [w('2026-10-30', 54.4)]), now), 'volume.today').text, /and 54\.4 workout minutes/);
  assert.match(find(completedFacts(mk(dates, [w('2026-10-30', 10)]), now), 'volume.today').text, /and 10 workout minutes/);
  const long = find(completedFacts(mk(dates, [w('2026-10-30', 54.4349)]), now), 'volume.today');
  assert.equal(long.numbers.minutes, 54.4349);
  assert.match(long.text, /and 54\.43 workout minutes/);
  // so-far today (in progress) keeps the same precision
  const n = '2026-10-30T12:00:00-08:00';
  const sofar = find(
    engine({ ...mk(dates, [w('2026-10-30', 10.04, 6)]), exportDate: n }, n, { dayMode: 'in_progress' }),
    'volume.today_so_far',
  );
  assert.equal(sofar.numbers.minutes, 10.04);
  assert.match(sofar.text, /and 10\.04 workout minutes, day not finished/);
});

test('look-back: body facts use only days before the last described day', () => {
  const dates = dayList('2026-10-01', 30);
  const base = mk(dates, [wk('2026-10-05')]);
  // the last completed day (Oct 29) was edited after now: an extreme reading
  base.dailySummaries = base.dailySummaries.map((d) =>
    d.date === '2026-10-29' ? { ...d, restingHeartRate: 120, sleepMinutes: { totalAsleep: 900 } } : d,
  );
  const midnight = '2026-10-30T00:00:00-08:00'; // completed: describes Oct 29
  const atNow = engine({ ...base, exportDate: midnight }, midnight);
  const later = engine({ ...base, exportDate: '2026-10-30T09:00:00-08:00' }, midnight);
  assert.equal(find(atNow, 'body.sleep').numbers.logged7, 7);
  assert.ok(find(atNow, 'body.sleep').numbers.average7 > 8);
  assert.equal(find(later, 'body.sleep').numbers.logged7, 6); // Oct 23 to 28
  assert.equal(find(later, 'body.resting_hr').numbers.logged7, 6);
  assert.ok(find(later, 'body.sleep').numbers.average7 < 8);
  assert.ok(find(later, 'volume.today_unlogged'), 'the described day is unlogged without its summary');
  assert.equal(
    JSON.stringify(later),
    JSON.stringify(
      engine({ ...base, exportDate: midnight, dailySummaries: base.dailySummaries.filter((d) => d.date !== '2026-10-29') }, midnight),
    ),
  );
  // in progress (the last described day is Oct 29): the same
  const noon = '2026-10-30T12:00:00-08:00';
  const lateP = engine({ ...base, exportDate: '2026-10-30T20:00:00-08:00' }, noon, { dayMode: 'in_progress' });
  assert.equal(find(lateP, 'body.sleep').numbers.logged7, 6);
  assert.equal(find(engine({ ...base, exportDate: noon }, noon, { dayMode: 'in_progress' }), 'body.sleep').numbers.logged7, 7);
  // earlier days are still used
  assert.equal(find(later, 'body.sleep').numbers.logged28, 27);
});

test('forgetting a date forgets the whole workout when its twin record (another offset) falls on another local date', () => {
  const dates = dayList('2026-10-01', 30);
  const now = '2026-10-31T00:00:00-08:00';
  // one workout, the same instant (2026-10-21T04:00Z), written in two offsets: Oct 20 local (-08:00) and Oct 21 local (+10:00)
  const a = { activityType: 'Running', start: '2026-10-20T20:00:00-08:00', end: '2026-10-20T20:45:00-08:00', durationMin: 45 };
  const b = { activityType: 'Running', start: '2026-10-21T14:00:00+10:00', end: '2026-10-21T14:45:00+10:00', durationMin: 45 };
  assert.equal(Date.parse(a.start), Date.parse(b.start));
  const other = wk('2026-10-10');
  const snap = { ...mk(dates, [other, a, b]), exportDate: now };
  const clean = { ...mk(dates, [other]), exportDate: now };
  const noRecords = (d) => ({ ...clean, dailySummaries: clean.dailySummaries.filter((x) => x.date !== d) });
  for (const d of ['2026-10-20', '2026-10-21']) {
    const got = engine(snap, now, { forgottenDays: [d] });
    assert.equal(JSON.stringify(got), JSON.stringify(engine(noRecords(d), now)), d);
    assert.equal(find(got, 'volume.28d').numbers.workouts, 1, d); // only Oct 10's: the duplicate is gone from both dates
    assert.ok(!JSON.stringify(got).includes('45'), `${d}: the forgotten workout's minutes appear`);
  }
  // not forgotten: counted once
  assert.equal(find(engine(snap, now), 'volume.28d').numbers.workouts, 2);
});

test('target progress: a percentage only for a non-zero value with a ratio from 0.1 to 10', () => {
  const dates = dayList('2026-10-01', 30);
  const now = '2026-10-30T22:00:00-08:00';
  const text = (n, target) => {
    const work = dayList('2026-10-24', n).map((d) => wk(d));
    return find(completedFacts(mk(dates, work, { target: { workoutsPerWeek: target } }), now), 'goal.target_progress');
  };
  assert.equal(
    text(2, 4).text,
    'Progress to the target of 4 workouts per week: 2 counted workouts (10 minutes or more) in the last 7 days, ratio 0.50 to the target (50.0% of the target).',
  );
  assert.equal(text(2, 4).numbers.percentOfTarget, 50);
  assert.equal(text(4, 4).text.endsWith('ratio 1.00 to the target (100.0% of the target).'), true);
  assert.equal(
    text(0, 4).text,
    'Progress to the target of 4 workouts per week: 0 counted workouts (10 minutes or more) in the last 7 days, ratio 0 to the target.',
  );
  assert.equal(text(0, 4).numbers.percentOfTarget, null);
  assert.equal(text(0, 4).numbers.ratio, 0);
  assert.equal(text(1, 20).text.endsWith('ratio 0.05 to the target.'), true); // below 0.1
  assert.equal(text(1, 20).numbers.percentOfTarget, null);
  assert.equal(text(7, 0.5).text.endsWith('ratio 14.00 to the target.'), true); // above 10
  assert.equal(text(5, 0.5).text.endsWith('ratio 10.00 to the target (1000.0% of the target).'), true); // exactly 10
  assert.equal(text(1, 10).text.endsWith('ratio 0.10 to the target (10.0% of the target).'), true); // exactly 0.1
});

test('the window of a fact is the days it represents when history is short', () => {
  const run = (days) =>
    completedFacts(
      ...(() => {
        const g = generateScenario('thin', 3, { days });
        return [g.snapshot, g.now];
      })(),
    );
  /** @type {[number, string, string, number][]} */
  const windows = [
    [14, '14d', '14d', 2],
    [20, '14d', '20d', 2],
    [21, '21d', '21d', 3],
    [27, '21d', '27d', 3],
    [28, '28d', '28d', 4],
    [60, '28d', '28d', 4],
  ];
  for (const [days, perWeekWindow, gapWindow, weeks] of windows) {
    const f = run(days);
    const pw = find(f, 'regularity.per_week');
    assert.equal(pw.window, perWeekWindow, `${days} days: per_week`);
    assert.equal(pw.numbers.perWeek.length, weeks);
    assert.match(pw.text, new RegExp(`in each of the last ${weeks} weeks`));
    const gap = find(f, 'regularity.longest_gap');
    assert.equal(gap.window, gapWindow, `${days} days: gap`);
    assert.match(gap.text, new RegExp(`in the last ${gapWindow.slice(0, -1)} days`));
    assert.equal(gap.numbers.windowDays, Number(gapWindow.slice(0, -1)));
  }
});
