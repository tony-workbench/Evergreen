// The fact engine on generated histories and the sample people: planted events are found, noise is not.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { completedFacts } from './helpers/completed-day.mjs';
import { generateScenario, SCENARIO_KINDS } from '../src/scenarios/generate.mjs';
import { find } from './helpers/facts.mjs';

const dir = new URL('../fixtures/personas/', import.meta.url);

const personas = readdirSync(dir)
  .filter((f) => f.endsWith('.json'))
  .map((f) => JSON.parse(readFileSync(new URL(f, dir), 'utf8')));

const SEEDS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];

test('abstains below 14 days: only the not-enough-history statement, no comparison', () => {
  for (const days of [3, 7, 13]) {
    const { snapshot, now } = generateScenario('thin', 5, { days });
    const facts = completedFacts(snapshot, now);
    assert.equal(facts.length, 1, `${days} days`);
    assert.equal(facts[0].id, 'history.thin');
    assert.equal(facts[0].text, `${days} days of data; fewer than 14.`);
    assert.deepEqual(facts[0].numbers, { daysOfData: days, daysNeeded: 14, spanDays: days }); // the thin scenario logs consecutive days
    assert.equal(facts[0].window, `${days}d`); // the span from the first to the last logged date, not `day`
    assert.doesNotMatch(facts[0].text, /not enough|needed/i);
  }
  assert.equal(
    completedFacts(generateScenario('thin', 5, { days: 1 }).snapshot, '2026-11-18T21:00:00-08:00')[0].text,
    '1 day of data; fewer than 14.',
  );
  const empty = completedFacts(
    { exportDate: '2026-11-18T07:30:00-08:00', persona: { key: 'x' }, dailySummaries: [], workouts: [] },
    '2026-11-18T07:30:00-08:00',
  );
  assert.equal(empty[0].numbers.daysOfData, 0);
});

test('writes comparisons from 14 days on', () => {
  for (const days of [14, 28, 60]) {
    const { snapshot, now } = generateScenario('thin', 5, { days });
    const facts = completedFacts(snapshot, now);
    assert.ok(facts.length > 10, `${days} days`);
    assert.ok(!find(facts, 'history.thin'));
    assert.ok(find(facts, 'past.week_vs_avg'));
  }
});

test('states coverage when days are missing', () => {
  for (const seed of SEEDS) {
    const { snapshot, now, planted } = generateScenario('missing_days', seed);
    const facts = completedFacts(snapshot, now);
    const missing = planted[0].dates.length;
    assert.equal(find(facts, 'volume.28d').numbers.loggedDays, 28 - missing);
    assert.match(find(facts, 'volume.28d').text, new RegExp(`on ${28 - missing} logged days`));
    assert.equal(find(facts, 'volume.28d').numbers.unloggedDays, missing);
    assert.match(find(facts, 'volume.28d').text, /^Counted in the last 28 days \(.*; workouts of 10 minutes or more\)/);
    // a week with an unlogged day gets no comparison, only the statement with the counts
    const unloggedInWeek = planted[0].dates.filter((d) => d > '2026-11-11').length;
    assert.equal(find(facts, 'volume.week').numbers.unloggedDays, unloggedInWeek);
    if (unloggedInWeek > 0) {
      assert.deepEqual(find(facts, 'past.week_comparisons_skipped').numbers, { loggedDays: 7 - unloggedInWeek, windowDays: 7 });
      for (const id of ['past.week_vs_avg', 'past.week_rank', 'load.ratio', 'goal.workouts_per_week']) assert.ok(!find(facts, id), id);
    } else assert.ok(find(facts, 'past.week_vs_avg'));
  }
});

test('missing days are not counted as zero minutes', () => {
  const { snapshot, now } = generateScenario('missing_days', 3);
  const f = completedFacts(snapshot, now);
  const avg = find(f, 'past.today_vs_avg').numbers;
  const total = snapshot.workouts
    .filter((w) => w.start.slice(0, 10) < now.slice(0, 10) && w.start.slice(0, 10) >= '2026-10-21')
    .reduce((s, w) => s + w.durationMin, 0);
  assert.ok(Math.abs(avg.averageMinutesPerDay - total / avg.loggedDays) < 0.01);
  assert.ok(avg.loggedDays < 28);
});

test('a planted spike day is detected by a matching fact', () => {
  for (const seed of SEEDS) {
    const { snapshot, now, planted } = generateScenario('spike', seed);
    const facts = completedFacts(snapshot, now);
    const spike = find(facts, 'past.today_vs_highest');
    assert.ok(spike, `seed ${seed}: spike statement`);
    assert.ok(spike.numbers.ratio >= 2);
    assert.equal(spike.numbers.minutes, planted[0].minutes);
    assert.equal(find(facts, 'past.today_rank').numbers.rank, 1);
    assert.match(find(facts, 'past.today_vs_avg').text, /above/);
  }
});

test('a planted missed week is detected by matching facts', () => {
  for (const seed of SEEDS) {
    const { snapshot, now } = generateScenario('missed_week', seed);
    const facts = completedFacts(snapshot, now);
    assert.equal(find(facts, 'volume.week').numbers.workouts, 0);
    assert.equal(find(facts, 'regularity.per_week').numbers.perWeek[0], 0);
    assert.ok(find(facts, 'regularity.days_since_last').numbers.daysSinceLast >= 7);
    assert.ok(find(facts, 'regularity.longest_gap').numbers.gapDays >= 7);
    assert.equal(find(facts, 'past.week_vs_avg').numbers.ratio, 0);
    assert.equal(find(facts, 'past.week_vs_avg').numbers.percent, null); // no percentage for a value of 0
    assert.match(find(facts, 'past.week_vs_avg').text, /\(ratio 0, \d+ logged days before this week\)/);
    assert.equal(find(facts, 'past.week_vs_avg').numbers.direction, 'below');
  }
});

test('a comeback after a gap shows the gap and the resumed week', () => {
  for (const seed of SEEDS) {
    const { snapshot, now, planted } = generateScenario('comeback', seed);
    const facts = completedFacts(snapshot, now);
    assert.equal(find(facts, 'regularity.longest_gap').numbers.gapDays, planted[0].gapDays);
    const pw = find(facts, 'regularity.per_week').numbers.perWeek;
    assert.ok(pw[0] > 0 && pw[1] === 0);
  }
});

test('steady noise produces no spike statement on any day', () => {
  for (const seed of SEEDS) {
    const { snapshot, now } = generateScenario('steady', seed);
    const lastDay = now.slice(0, 10);
    for (let back = 0; back < 28; back++) {
      const d = new Date(Date.parse(`${lastDay}T12:00:00Z`) - back * 86400000).toISOString().slice(0, 10);
      const facts = completedFacts({ ...snapshot, exportDate: `${d}T21:00:00-08:00` }, `${d}T21:00:00-08:00`);
      assert.ok(!find(facts, 'past.today_vs_highest'), `seed ${seed} ${d}`);
    }
  }
});

test('personas produce no spike statement on any of their last 28 days except real outliers', () => {
  // Real persona days may include an unusually long session; the statement must then carry a ratio of at least 2.
  for (const snap of personas) {
    for (const s of snap.dailySummaries.slice(-28)) {
      const f = find(
        completedFacts({ ...snap, exportDate: `${s.date}T23:00:00-08:00` }, `${s.date}T23:00:00-08:00`),
        'past.today_vs_highest',
      );
      if (f) assert.ok(f.numbers.ratio >= 2);
    }
  }
});

test('duplicate workouts are counted once', () => {
  for (const seed of SEEDS) {
    const { snapshot, now, planted } = generateScenario('duplicates', seed);
    assert.ok(planted[0].indices.length > 3);
    const clean = { ...snapshot, workouts: snapshot.workouts.filter((_, i) => !planted[0].indices.includes(i)) };
    assert.deepEqual(completedFacts(snapshot, now), completedFacts(clean, now));
  }
});

test('local dates come from the offset in the timestamp, across a time-zone change', () => {
  for (const seed of SEEDS) {
    const { snapshot, now, planted } = generateScenario('tz_change', seed);
    const late = planted[0].lateWorkout;
    assert.equal(late.start.slice(0, 10), late.localDate);
    // On the local evening of the late workout the workout is today's; its UTC date would be the next day.
    const f = completedFacts(snapshot, `${late.localDate}T23:50:00-08:00`);
    const today = find(f, 'volume.today').numbers;
    assert.equal(today.date, late.localDate);
    assert.ok(today.minutes >= late.minutes);
    assert.ok(today.workouts >= 1);
    const yoga = find(f, 'mix.count').numbers.byActivity.Yoga;
    assert.ok(yoga >= 1);
    // Just after the change, in the new offset, the workout is still counted once on the previous day.
    const after = completedFacts(snapshot, now);
    assert.ok(find(after, 'mix.count').numbers.byActivity.Yoga >= 1);
  }
});

test('records after now are ignored', () => {
  const { snapshot } = generateScenario('steady', 4);
  const early = completedFacts(snapshot, '2026-11-10T21:00:00-08:00');
  const cut = {
    ...snapshot,
    workouts: snapshot.workouts.filter((w) => w.start.slice(0, 10) <= '2026-11-10'),
    dailySummaries: snapshot.dailySummaries.filter((s) => s.date <= '2026-11-10'),
  };
  assert.deepEqual(early, completedFacts(cut, '2026-11-10T21:00:00-08:00'));
});

test('same input gives byte-identical output, whatever the order or the clock type', () => {
  for (const kind of SCENARIO_KINDS) {
    const { snapshot, now } = generateScenario(kind, 11);
    const a = JSON.stringify(completedFacts(snapshot, now));
    assert.equal(a, JSON.stringify(completedFacts(JSON.parse(JSON.stringify(snapshot)), now)));
    const shuffled = { ...snapshot, workouts: [...snapshot.workouts].reverse(), dailySummaries: [...snapshot.dailySummaries].reverse() };
    assert.equal(a, JSON.stringify(completedFacts(shuffled, now)), kind);
    if (kind !== 'tz_change') assert.equal(a, JSON.stringify(completedFacts(snapshot, new Date(Date.parse(now)))), kind);
  }
  for (const persona of personas) {
    const now = `${persona.dailySummaries.at(-1).date}T23:00:00-08:00`;
    const snap = { ...persona, exportDate: now };
    assert.equal(JSON.stringify(completedFacts(snap, now)), JSON.stringify(completedFacts(snap, new Date(Date.parse(now)))));
  }
});

test('the input is not changed', () => {
  const { snapshot, now } = generateScenario('duplicates', 2);
  const before = JSON.stringify(snapshot);
  completedFacts(snapshot, now);
  assert.equal(JSON.stringify(snapshot), before);
});

test('the generator is deterministic and differs between seeds', () => {
  for (const kind of SCENARIO_KINDS) {
    assert.deepEqual(generateScenario(kind, 5), generateScenario(kind, 5));
    assert.notDeepEqual(generateScenario(kind, 5).snapshot, generateScenario(kind, 6).snapshot);
  }
  assert.throws(() => generateScenario('nope', 1));
});

test('no raw health value reaches any fact; only a resting heart rate daily average (3 or more readings) is a heart-rate figure', () => {
  // Plant a distinct raw value in every field the engine must never output. Each value is unique, so a match cannot be a coincidence.
  let n = 0;
  const plant = (snap) => {
    const planted = [];
    const uniq = (base) => {
      const v = Number((base + n++ * 0.01).toFixed(2));
      planted.push(v);
      return v;
    };
    const out = structuredClone(snap);
    out.workouts = out.workouts.map((w) => ({
      ...w,
      heartRate: { avg: uniq(1000.01), min: uniq(2000.01), max: uniq(3000.01) },
      distanceKm: uniq(4000.01),
      activeEnergyKcal: uniq(4500.01),
      route: [{ lat: uniq(5000.01), lon: uniq(6000.01) }],
      samples: [{ t: w.start, bpm: uniq(7000.01) }],
    }));
    out.dailySummaries = out.dailySummaries.map((d) => ({
      ...d,
      steps: uniq(9000.01),
      sleepMinutes: { ...(d.sleepMinutes || {}), core: uniq(8000.01), deep: uniq(8500.01), rem: uniq(8700.01), awake: uniq(8900.01) },
    }));
    return { snap: out, planted };
  };
  const cases = personas.map((p) => {
    const now = `${p.dailySummaries.at(-1).date}T23:00:00-08:00`;
    return [{ ...p, exportDate: now }, now];
  });
  for (const kind of SCENARIO_KINDS) {
    const g = generateScenario(kind, 3);
    cases.push([g.snapshot, g.now]);
  }
  let checked = 0;
  for (const [base, now] of cases) {
    const { snap, planted } = plant(base);
    const facts = completedFacts(snap, now);
    const serialized = JSON.stringify(facts);
    for (const v of planted) {
      const token = String(v);
      assert.ok(
        !new RegExp(`(?<![\\d.])${token.replace('.', '\\.')}(?![\\d])`).test(serialized),
        `planted raw value ${token} found in facts`,
      );
      checked++;
    }
    // Same facts as without the planted fields: raw data does not influence the output at all.
    assert.equal(serialized, JSON.stringify(completedFacts(base, now)));
    // The only heart-rate figure allowed: the resting heart rate daily average, from at least 3 readings in each window.
    for (const f of facts) {
      const mentions = /heart/i.test(f.text) || /heart/i.test(Object.keys(f.numbers).join(' '));
      if (f.id === 'body.resting_hr') {
        assert.ok(f.numbers.logged7 >= 3 && f.numbers.logged28 >= 3, 'resting heart rate average needs 3 or more readings');
        assert.deepEqual(Object.keys(f.numbers).sort(), [
          'average28',
          'average7',
          'difference',
          'direction',
          'exact',
          'logged28',
          'logged7',
        ]);
      } else assert.ok(!mentions, `${f.id} mentions heart rate`);
      assert.doesNotMatch(f.text, /route|sample|latitude|longitude|distance|kcal|\bkm\b/i);
    }
  }
  assert.ok(checked > 200);
});

test('a target in the snapshot adds a progress fact, and none is invented without one', () => {
  const { snapshot, now } = generateScenario('steady', 2);
  assert.ok(!find(completedFacts(snapshot, now), 'goal.target_progress'));
  const f = find(completedFacts({ ...snapshot, target: { workoutsPerWeek: 5 } }, now), 'goal.target_progress');
  assert.equal(f.numbers.target, 5);
  assert.equal(f.numbers.workouts7, 4);
  assert.equal(f.numbers.percentOfTarget, 80);
});

test('every planted date and value matches a real record in the snapshot', () => {
  const dateOf = (w) => w.start.slice(0, 10);
  for (const kind of SCENARIO_KINDS) {
    for (const seed of [1, 2, 3, 4, 5, 6]) {
      const { snapshot, planted } = generateScenario(kind, seed);
      const ws = snapshot.workouts;
      const sums = new Set(snapshot.dailySummaries.map((d) => d.date));
      for (const p of planted) {
        const label = `${kind}/${seed}`;
        if (p.type === 'spike') {
          const w = ws.find((x) => dateOf(x) === p.date && x.durationMin === p.minutes);
          assert.ok(w, `${label} spike record`);
          assert.ok(p.previousHighestMinutes > 0 && Math.abs(p.multiple - p.minutes / p.previousHighestMinutes) < 0.01);
          assert.equal(Math.max(...ws.filter((x) => dateOf(x) < p.date).map((x) => x.durationMin)), p.previousHighestMinutes);
        }
        if (p.type === 'missed_week') {
          assert.ok(!ws.some((x) => dateOf(x) >= p.start && dateOf(x) <= p.end), `${label} no workout in the missed week`);
          assert.ok(sums.has(p.start) && sums.has(p.end), `${label} the missed week is logged`);
          assert.ok(
            ws.some((x) => dateOf(x) === p.lastWorkoutBefore),
            `${label} last workout before`,
          );
          assert.equal(
            ws
              .filter((x) => dateOf(x) < p.start)
              .map(dateOf)
              .pop(),
            p.lastWorkoutBefore,
          );
        }
        if (p.type === 'comeback') {
          assert.ok(
            ws.some((x) => dateOf(x) === p.resumedOn),
            `${label} first workout after the gap is on ${p.resumedOn}`,
          );
          assert.ok(
            ws.some((x) => dateOf(x) === p.lastWorkoutBeforeGap),
            `${label} last workout before the gap`,
          );
          assert.ok(!ws.some((x) => dateOf(x) > p.lastWorkoutBeforeGap && dateOf(x) < p.resumedOn), `${label} nothing inside the gap`);
          assert.equal(p.gapDays, Math.round((Date.parse(p.resumedOn) - Date.parse(p.lastWorkoutBeforeGap)) / 86400000) - 1);
          assert.ok(p.gapDays >= 14);
        }
        if (p.type === 'missing_days') {
          for (const d of p.dates) assert.ok(!sums.has(d) && !ws.some((x) => dateOf(x) === d), `${label} ${d} has no record`);
        }
        if (p.type === 'duplicates') {
          for (const i of p.indices) assert.deepEqual(ws[i], ws[i - 1], `${label} index ${i} repeats the one before`);
        }
        if (p.type === 'tz_change') {
          assert.ok(
            ws.some((x) => x.start === p.lateWorkout.start),
            `${label} late workout`,
          );
          assert.ok(ws.some((x) => x.start.endsWith(p.offsetAfter) && dateOf(x) >= p.changeDate));
          assert.ok(ws.some((x) => x.start.endsWith(p.offsetBefore) && dateOf(x) < p.changeDate));
        }
        if (p.type === 'thin') assert.equal(new Set([...sums, ...ws.map(dateOf)]).size, p.days);
      }
    }
  }
  // the earlier mistake: the comeback must not report a resume date that has no workout
  const c = generateScenario('comeback', 1).planted[0];
  assert.ok(generateScenario('comeback', 1).snapshot.workouts.some((w) => w.start.startsWith(c.resumedOn)));
});
