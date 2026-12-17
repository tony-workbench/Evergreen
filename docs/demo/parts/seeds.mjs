// Made-up people for the page, the same as the app's own seeded launches (app/Evergreen/Background/UITestSeed.swift): four
// weeks of 7 AM runs and a working week of meetings, or someone who trains at home.
import { DAY, HOUR, MINUTE, TODAY, iso, isoDay, weekdayIndex } from './clock.mjs';

const RUN_MINUTES = 40;
const HISTORY_DAYS = 28;

const workouts = Array.from({ length: HISTORY_DAYS }, (_, index) => {
  const start = TODAY - (index + 1) * DAY + 7 * HOUR;
  const end = start + RUN_MINUTES * MINUTE;
  return { activityType: 'Running', start: iso(start), end: iso(end), avgHeartRate: 148, distanceKm: 7 };
});
const daily = workouts.map((_, index) => ({
  date: isoDay(TODAY - (index + 1) * DAY),
  sleepMin: 430 + ((index * 7) % 5) * 6,
  restingHeartRate: 54 + (index % 3),
}));

/** What Apple Health would hold, in the shape the plan engine reads. */
export const runnerHistory = { workouts, daily };
export const emptyHistory = { workouts: [], daily: [] };

/** Two or three meetings on each weekday ahead, none near the usual run. */
export const meetings = Array.from({ length: 6 }, (_, index) => index + 1).flatMap((ahead) => {
  const day = TODAY + ahead * DAY;
  if (weekdayIndex(day) > 4) return [];
  const hours = ahead % 2 ? [[9, 10], [12, 13], [15, 17]] : [[10, 11], [13, 15]]; // prettier-ignore
  return hours.map(([from, to]) => ({ start: day + from * HOUR, end: day + to * HOUR }));
});

/** Rain from six in the morning to noon on the day after today; the rest is dry. */
export const rainChance = (hour) => (hour >= 6 && hour < 12 ? 85 : 5);

/** The gyms the app's rain seed finds nearby. */
export const gyms = [
  { name: 'Corner Gym', away: '450 m' },
  { name: 'Riverside Fitness', away: '1.3 km' },
  { name: 'Climbing Hall', away: '3.3 km' },
];

/** The rules of someone training at home: the app's defaults, with a chair and a table to train with, today a training day. */
export const homeRules = {
  restWeekdays: [5, 6],
  sessionMinutes: { min: 20, max: 25 },
  window: { from: '12:00', to: '20:30' },
  mornings: false,
  equipment: ['chair', 'table'],
  avoid: [],
  movements: {},
};
