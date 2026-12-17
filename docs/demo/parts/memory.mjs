// What Evergreen remembers about the made-up person, held by the real memory engine: rolled from the history once, turned
// into its table by the engine's own rules, and changed only by "Stop", "Restore" and "Forget".
import { DAY, NOW, TODAY, iso, isoDay } from './clock.mjs';
import { call } from './engines.mjs';
import { memoryHost, sha256 } from './host.mjs';
import { oneDecimal, remembered, rowTitle, usualTime, volume } from './words.mjs';

const WHO = { root: '/memory', user: 'usr_0123456789abcdef' };
/** The kinds "Forget everything" names, as in app/Evergreen/Memory/MemoryEngine.swift. */
const COMPUTED = ['profile', 'rolling'];

/** One person's memory. */
export class Memory {
  /** The rows the person stopped: the table leaves them out, and the app keeps them for "Restore". */
  stopped = [];
  forgotten = false;

  /** @param {{workouts: any[], daily: any[]}} history - Their history, as in seeds.mjs. */
  constructor(history) {
    globalThis.memoryIO = memoryHost();
    this.history = history;
    this.#learn();
  }

  /** What is remembered and in use. */
  get rows() {
    return this.#ask('memoryTable', { now: iso(NOW) }).rows ?? [];
  }

  /** The remembered lines in the app's words, as Ask Evergreen reads them. */
  get lines() {
    return this.rows.map((row) => ({ key: row.key, text: remembered(row) }));
  }

  get stoppedLines() {
    return this.stopped.map((row) => ({ key: row.key, text: remembered(row) }));
  }

  title(key) {
    const row = [...this.rows, ...this.stopped].find((one) => one.key === key);
    return row ? rowTitle(row) : 'that';
  }

  stop(key) {
    const row = this.rows.find((one) => one.key === key);
    if (!row) return;
    this.#ask('memoryReject', { now: iso(NOW), key });
    this.stopped.push(row);
  }

  restore(key) {
    this.#ask('memoryRestore', { now: iso(NOW), key });
    this.stopped = this.stopped.filter((row) => row.key !== key);
  }

  /** The days offered for forgetting, latest first, as `YYYY-MM-DD`: the kept ones of the last seven, so each has its own weekday. */
  get days() {
    const days = this.#ask('memoryState').days ?? [];
    return days.filter((day) => day >= isoDay(TODAY - 7 * DAY)).reverse();
  }

  forgetDay(day) {
    this.#ask('memoryForget', { what: 'day', date: day, snapshot: this.#snapshot(NOW) });
  }

  forgetEverything() {
    for (const kind of COMPUTED) this.#ask('memoryForget', { what: 'derived', kind });
    this.stopped = [];
    this.forgotten = true;
  }

  rememberAgain() {
    for (const kind of COMPUTED) this.#ask('memoryRestore', { what: 'derived', kind });
    this.forgotten = false;
    this.#learn();
  }

  /** What "What I remember" shows, in its two groups: usual times with their days, figures of the body, and sentences. */
  get shown() {
    const routine = { patterns: [], sentences: [] };
    const figures = [];
    const { rows } = this;
    const weekly = rows.find((row) => row.kind === 'weekly_volume');
    const mix = rows.find((row) => row.kind === 'mix');
    for (const row of rows) {
      const { data } = row;
      if (row.kind === 'usual_slot') {
        const sentence = usualTime(data.activity, data.hour);
        let pattern = routine.patterns.find((one) => one.sentence === sentence);
        if (!pattern) routine.patterns.push((pattern = { sentence, days: {} }));
        pattern.days[data.weekday] = row.key;
      } else if (row.kind === 'sleep') {
        figures.unshift({
          key: row.key,
          value: `${oneDecimal(data.hours7d)} h`,
          caption: `Sleep a night, usually ${oneDecimal(data.hours28d)} h`,
        });
      } else if (row.kind === 'resting_hr') {
        figures.push({
          key: row.key,
          value: `${Math.round(data.bpm7d)} bpm`,
          caption: `Resting heart rate, usually ${Math.round(data.bpm28d)}`,
        });
      } else if (weekly && mix && (row === weekly || row === mix)) {
        const text = volume(weekly.data.workoutsPerWeek, mix.data.byActivity);
        if (row === mix) routine.sentences.push({ keys: [weekly.key, mix.key], text });
      } else {
        routine.sentences.push({ keys: [row.key], text: remembered(row) });
      }
    }
    return { routine, figures };
  }

  #ask(name, more = {}) {
    return call(name, { ...WHO, ...more });
  }

  /** Yesterday's roll, then the day's memory update, answered by the engine's own rules. */
  #learn() {
    this.#ask('memoryRoll', { now: iso(TODAY), snapshot: this.#snapshot(TODAY) });
    const request = this.#ask('memoryDailyRequest', { now: iso(NOW), outcomes: [] });
    if (!request.evidence?.length) return;
    this.#ask('memoryDailyApply', { now: iso(NOW), day: request.day, proposals: call('memoryDemoModel', request) });
  }

  #snapshot(at) {
    return {
      exportDate: iso(at),
      persona: { key: 'made-up' },
      dailySummaries: this.history.daily.map((day) => ({
        date: day.date,
        restingHeartRate: day.restingHeartRate,
        sleepMinutes: { totalAsleep: day.sleepMin },
      })),
      workouts: this.history.workouts.map(({ activityType, start, end }) => ({
        id: `wk_${sha256(start).slice(0, 16)}`,
        activityType,
        start,
        end,
        durationMin: (Date.parse(end) - Date.parse(start)) / 60000,
        source: 'phone',
      })),
    };
  }
}
