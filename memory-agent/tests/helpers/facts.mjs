// What the fact tests share.

/** @import { Snapshot, Workout } from '../../src/types.mjs' */

export const find = (facts, id) => facts.find((f) => f.id === id);
/** @type {(dates: string[], workouts?: Workout[], extra?: object) => Snapshot} */
export const mk = (dates, workouts = [], extra = {}) => ({
  exportDate: '2020-01-01T00:00:00Z', // exported before any `now` used here
  persona: { key: 't' },
  dailySummaries: dates.map((date) => ({ date, restingHeartRate: 50, sleepMinutes: { totalAsleep: 420 } })),
  workouts,
  ...extra,
});
export const dayList = (from, n) =>
  Array.from({ length: n }, (_, i) => new Date(Date.parse(`${from}T12:00:00Z`) + i * 86400000).toISOString().slice(0, 10));
/** @type {(date: string, type?: string, hour?: number, min?: number, extra?: Partial<Workout>) => Workout} */
export const wk = (date, type = 'Running', hour = 7, min = 30, extra = {}) => ({
  activityType: type,
  start: `${date}T${String(hour).padStart(2, '0')}:00:00-08:00`,
  end: `${date}T${String(hour).padStart(2, '0')}:30:00-08:00`,
  durationMin: min,
  ...extra,
});

export const TODAY_COMPARISONS = ['past.today_vs_avg', 'past.today_vs_highest', 'past.today_rank'];
export const stripToday = (facts) =>
  facts.filter((f) => !['volume.today', 'volume.today_so_far', 'volume.today_unlogged', ...TODAY_COMPARISONS].includes(f.id));
