// planContext: the numbers the agent reasons from, worked out by code.
import { TIRED_WORDS } from './words.mjs';
import { situation, freeOn } from './situation.mjs';
import { isoDT, dayISO, WEEKDAYS, US_MIN } from '../pytime.mjs';
import {
  HARD_EFFORT,
  MIN_SESSION,
  WORN_RUN_MAX_MIN,
  BREAK_IN_MIN,
  TODAY_LEAD_MIN,
  LONG_RUN_MIN,
  intensityOf,
  TAPER_DAYS,
  DAYS,
  DAY_BEFORE_RACE,
} from '../workouts.mjs';
import { ACTIVITIES, INTENSITIES } from '../memory.mjs';
import { rulesView, dayKindsView } from '../rules.mjs';
import { homeWeekView } from '../homeweek.mjs';

/** @import { PlanInput, PlanNumbers } from '../types.mjs' */

export const MIN_MINUTES = 10;
export const MAX_MINUTES = 180;

const readinessText = (tired) =>
  tired.length
    ? `Take it easier for now, because ${tired.map((k) => TIRED_WORDS[k]).join(' and ')}.`
    : 'Sleep and resting heart rate look normal.';

/**
 * The numbers the agent reasons from, worked out by code.
 * @param {PlanInput} ctx
 * @returns {PlanNumbers}
 */
export function planContext(ctx) {
  const s = situation(ctx);
  return {
    now: isoDT(s.now),
    window: windowView(s),
    usualWeek: usualWeekView(s),
    ...weekNumbers(s),
    readiness: { status: s.tired.length ? 'ease_off' : 'normal', signals: s.tired, text: readinessText(s.tired) },
    freeSlots: freeSlotsOf(s),
    shoe: s.shoe ? { ...s.shoe, newPairArrives: s.newPairArrives !== null ? dayISO(s.newPairArrives) : null } : null,
    race: raceView(s),
    newPairArrives: s.newPairArrives !== null ? dayISO(s.newPairArrives) : null,
    stoppedKeys: s.stoppedKeys,
    memoryKeys: s.memoryKeys,
    stoppedSlots: s.stopped.map((x) => ({
      weekday: x.weekday,
      weekdayName: WEEKDAYS[x.weekday],
      activity: x.activity,
      hour: x.hour,
      ...(x.activity === 'other' ? { label: x.label } : {}),
    })),
    usuallyHardDays: [...s.week]
      .filter(([, u]) => u.effort !== null && u.effort >= HARD_EFFORT)
      .map(([wd]) => wd)
      .sort((a, b) => a - b),
    activities: ACTIVITIES,
    intensities: INTENSITIES,
    limits: {
      minMinutes: MIN_MINUTES,
      maxMinutes: MAX_MINUTES,
      shortestSession: MIN_SESSION,
      wornShoeRunMin: WORN_RUN_MAX_MIN,
      breakInRunMin: BREAK_IN_MIN,
    },
    ...rulesContext(s),
  };
}

const windowView = (s) => ({
  from: dayISO(s.today),
  to: dayISO(s.today + s.days - 1),
  earliestStart: isoDT({ mic: s.now.mic + TODAY_LEAD_MIN * US_MIN, off: s.now.off }),
});
const weekNumbers = (s) => ({
  usualDaysPerWeek: s.usualDays,
  maxSessions: s.maxSessions,
  mostDaysInARow: s.streak,
  usualMinutes: s.minutes.usual,
  minutesRatio: s.minutes.ratio,
  maxMinutes: s.minutes.limit,
  loadUnit: s.unit,
  loadThisWeek: s.load7,
  loadUsual: s.loadUsual,
  loadCap: s.loadCap,
});

function freeSlotsOf(s) {
  const freeSlots = [];
  for (let i = 0; i < s.days; i += 1) freeSlots.push(...freeOn(s, s.today + i));
  return freeSlots;
}

const usualWeekView = (s) =>
  [...s.week]
    .filter(([, u]) => u.activity !== null)
    .sort((a, b) => a[0] - b[0])
    .map(([wd, u]) => ({
      weekday: wd,
      weekdayName: WEEKDAYS[wd],
      activity: u.activity === 'run' && wd === s.long && u.minutes >= LONG_RUN_MIN ? 'long_run' : u.activity,
      minutes: u.minutes,
      hour: u.hour,
      intensity: u.effort === null ? (u.activity === 'other' ? 'steady' : null) : intensityOf(u.effort),
      basedOn: u.key ? [u.key] : [],
      ...(u.activity === 'other' ? { label: u.label ?? null } : {}),
    }));

function raceView(s) {
  if (s.raceDate === null) return null;
  const daysAway = s.raceDate - s.today;
  return {
    date: dayISO(s.raceDate),
    daysAway,
    taper: daysAway > 0 && daysAway <= TAPER_DAYS + DAYS,
    restDay: dayISO(s.raceDate - DAY_BEFORE_RACE),
  };
}

const rulesContext = (s) =>
  s.rules
    ? {
        rules: rulesView(s.rules),
        days: dayKindsView(s.rules, s.dayKinds, { firstDay: s.today, days: s.days }),
        homeWeek: homeWeekView(s.home, s.homeWeek),
      }
    : {};
