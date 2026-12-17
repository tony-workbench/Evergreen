// planBrief: the week's limits as sentences for the model that proposes it.
import { WEEKDAY_NAMES, weekdayOf, parseDay, clock, dayISO } from '../pytime.mjs';
import { NOUN, PLURAL } from './words.mjs';
import { planContext, MIN_MINUTES, MAX_MINUTES } from './context.mjs';
import { TODAY_END_HOUR, HIGH_LOAD_RATIO, DAY_BEFORE_RACE, TAPER_DAYS, DAYS, WORN_RUN_MAX_MIN, BREAK_IN_MIN } from '../workouts.mjs';
import { EFFORT_OF } from './situation.mjs';
import { FOCUS_WORDS } from '../homeweek.mjs';

/** @import { PlanInput } from '../types.mjs' */

const BOTH_TIRED = 2; // both readiness signals (sleep and resting heart rate) are raised
const CLOCK_HOURS = [0, 2]; // where the hours and the minutes sit in "HH:MM"
const CLOCK_MINUTES = [3, 5];
const LAST_DAY_OFFSET = 1; // a span of n days ends n - 1 days after its first

const ordinal = (n) => `${n}${n % 100 >= 11 && n % 100 <= 13 ? 'th' : (['th', 'st', 'nd', 'rd'][n % 10] ?? 'th')}`;
const dayWords = (iso) => `${WEEKDAY_NAMES[weekdayOf(parseDay(iso))]} the ${ordinal(Number(iso.slice(8, 10)))}`;
const timeWords = (iso) => clock(Number(iso.slice(11, 13)), Number(iso.slice(14, 16)));
const nameOf = (u) => (u.activity === 'other' ? u.label || 'another activity' : NOUN[u.activity]);

/**
 * The constraints of this week as plain lines for the model that proposes it, so it does no arithmetic and meets every rule
 * checkPlan applies before it is told off by one. Each line is one sentence a person could read: no keys, no field names.
 * @param {{ context: PlanInput } | PlanInput} args
 * @returns {{ lines: string[] }}
 */
export function planBrief(args) {
  const c = planContext(/** @type {{ context?: PlanInput }} */ (args)?.context ?? /** @type {PlanInput} */ (args));
  const lines = [];
  windowLines(c, lines);
  usualLines(c, lines);
  limitLines(c, lines);
  lines.push(readinessLine(c.readiness.signals));
  raceLines(c, lines);
  shoeLines(c, lines);
  if (c.rules) rulesBrief(c, lines);
  dayLines(c, lines);
  lines.push('Say a session comes from a habit only when that habit is in the memory you were given.');
  for (const x of c.stoppedSlots)
    lines.push(
      `Do not plan ${x.activity === 'other' ? x.label || 'sessions' : PLURAL[x.activity]} on ${WEEKDAY_NAMES[x.weekday]} at ${clock(x.hour)}.`,
    );
  if (c.stoppedKeys.length) lines.push('Do not bring back any habit that was stopped.');
  return { lines };
}

function windowLines(c, lines) {
  lines.push(
    `Plan from today, ${dayWords(c.window.from)}, through ${dayWords(c.window.to)}; today nothing starts before ${timeWords(c.window.earliestStart)} or ends after ${clock(TODAY_END_HOUR)}.`,
  );
  lines.push('Use only activities the app knows, and give each session a day, a start time and a length.');
  lines.push(`Every session lasts between ${MIN_MINUTES} and ${MAX_MINUTES} minutes, and no two sessions overlap.`);
}

// The usual week, one line per activity, hour, length and effort, with the days it falls on.
function usualLines(c, lines) {
  const groups = new Map();
  for (const u of c.usualWeek) {
    const id = `${nameOf(u)}|${u.hour}|${u.minutes}|${u.intensity}`;
    if (!groups.has(id)) groups.set(id, { u, days: [] });
    groups.get(id).days.push(u.weekdayName);
  }
  for (const { u, days } of groups.values()) {
    lines.push(
      `Usual: ${nameOf(u)} ${days.join(', ')} at ${clock(u.hour)}${u.minutes ? `, ${u.minutes} minutes` : ''}${u.intensity ? `, ${u.intensity}` : ''}.`,
    );
  }
  if (!groups.size) lines.push('No usual week is known yet, so keep this one light.');
}

function limitLines(c, lines) {
  lines.push(
    `${c.usualDaysPerWeek ? `Usually ${c.usualDaysPerWeek} training ${c.usualDaysPerWeek === 1 ? 'day' : 'days'} a week; at` : 'At'} most ${c.mostDaysInARow} training days in a row before a rest day.`,
  );
  if (c.loadCap !== null) {
    lines.push(
      c.loadUnit === 'minutes'
        ? `The whole week can hold about ${c.loadCap} minutes of training.`
        : `The whole week can hold about ${Math.floor(c.loadCap / EFFORT_OF.steady)} minutes at a steady effort; hard minutes count for more, easy ones for less.`,
    );
  }
  lines.push(`At most ${c.maxSessions} training ${c.maxSessions === 1 ? 'session' : 'sessions'} this week.`);
  if (c.maxMinutes !== null)
    lines.push(
      `At most ${c.maxMinutes} minutes of training this week${c.minutesRatio !== null && c.minutesRatio > HIGH_LOAD_RATIO ? ', because the last 7 days were heavier than usual' : ''}.`,
    );
  const hard = c.usuallyHardDays.map((wd) => WEEKDAY_NAMES[wd]);
  lines.push(
    `Hard days go back to back only on days that are both usually hard${hard.length ? ` (usually hard: ${hard.join(', ')})` : ''}.`,
  );
}

function readinessLine(tired) {
  if (!tired.length) return 'Sleep and resting heart rate look normal.';
  const cause =
    tired.length === BOTH_TIRED
      ? 'Sleep has been short and resting heart rate is up'
      : tired[0] === 'sleep'
        ? 'Sleep has been short lately'
        : 'Resting heart rate is up';
  return `${cause}: nothing hard today or tomorrow.`;
}

function raceLines(c, lines) {
  if (!(c.race && c.race.daysAway >= 0)) return;
  const last = parseDay(c.window.to);
  const raceDay = parseDay(c.race.date);
  if (raceDay - DAY_BEFORE_RACE <= last)
    lines.push(
      `Race ${dayWords(c.race.date)}: nothing else that day${c.race.daysAway >= DAY_BEFORE_RACE ? `, and rest on ${dayWords(c.race.restDay)}` : ''}.`,
    );
  if (c.race.daysAway > DAY_BEFORE_RACE && raceDay - parseDay(c.window.from) <= TAPER_DAYS + DAYS - LAST_DAY_OFFSET) {
    lines.push(
      `With the race ${c.race.daysAway} days away, runs in the ${TAPER_DAYS} days before it stay at about four fifths of their usual length, the longest run at three fifths.`,
    );
  }
}

function shoeLines(c, lines) {
  const arrives = c.newPairArrives;
  if (c.shoe && c.shoe.status === 'replace')
    lines.push(
      `The running shoes are nearly worn out: no run longer than ${WORN_RUN_MAX_MIN} minutes${arrives ? ` until the new pair arrives on ${dayWords(arrives)}` : ''}.`,
    );
  if (arrives)
    lines.push(`The first two runs after the new pair arrives on ${dayWords(arrives)} are easy and at most ${BREAK_IN_MIN} minutes.`);
}

// Each day of the window: what is free, or that nothing is planned on a rest day or a day out.
function dayLines(c, lines) {
  const byDay = new Map();
  for (const f of c.freeSlots) {
    if (!byDay.has(f.day)) byDay.set(f.day, []);
    byDay.get(f.day).push(`${timeWords(f.start)} to ${timeWords(f.end)}`);
  }
  for (let d = parseDay(c.window.from); d <= parseDay(c.window.to); d += 1) lines.push(dayLine(c, byDay, d));
}

function dayLine(c, byDay, d) {
  const free = byDay.get(dayISO(d));
  const kind = c.days?.find((x) => x.day === dayISO(d))?.kind;
  if (kind === 'rest' || kind === 'out')
    return `${dayWords(dayISO(d))} is ${kind === 'rest' ? "a rest day by the person's rules" : 'a day out'}: plan nothing.`;
  return free ? `Free on ${dayWords(dayISO(d))}: ${free.join(', ')}.` : `Nothing is free on ${dayWords(dayISO(d))}.`;
}

const listWords = (xs) => (xs.length <= 1 ? xs.join('') : `${xs.slice(0, -1).join(', ')} or ${xs[xs.length - 1]}`);
const ruleClock = (text) => clock(Number(text.slice(...CLOCK_HOURS)), Number(text.slice(...CLOCK_MINUTES)));

// The person's rules as sentences. Only home, out and rest reach the model: never where an event is or what it is called.
function rulesBrief(c, lines) {
  const r = c.rules;
  const never = r.restWeekdays.map((wd) => WEEKDAY_NAMES[wd]);
  lines.push(`The person's own rules: never plan on ${never.length ? `${listWords(never)}, or on ` : ''}a day they are out.`);
  lines.push(
    `Every day at home with time to train has exactly one strength session of ${r.sessionMinutes.min} to ${r.sessionMinutes.max} minutes, starting between ${ruleClock(r.window.from)} and ${ruleClock(r.window.to)}.`,
  );
  for (const d of c.homeWeek.days) {
    if (d.done) lines.push(`${dayWords(d.day)}: the strength session is already done, so plan no strength that day.`);
    else if (d.focus)
      lines.push(`${dayWords(d.day)} is at home: a ${FOCUS_WORDS[d.focus]} strength session, first free at ${timeWords(d.first)}.`);
  }
  if (c.homeWeek.note) lines.push(c.homeWeek.note);
}
