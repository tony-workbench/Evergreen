// The week as sessions with the rules each one met, before any wording.
import { InputError, parseDT, parseDay, hourOf, addUs, US_MIN, dayOf, weekdayOf, atDay, clock, minuteOf } from '../pytime.mjs';
import { readRules, readDayKinds } from '../rules.mjs';
import { homeContextOf, homeWeek, isDone, offOf, homeWeekView } from '../homeweek.mjs';
import { pyRound, pySum } from '../pynum.mjs';
import { readHistory } from '../history.mjs';
import {
  signals,
  usualWeek,
  longDay,
  tiredSignals,
  DAYS,
  MIN_SESSION,
  HARD_EFFORT,
  EASY_EFFORT,
  sessionLimit,
  minutesBudget,
} from './signals.mjs';
import { readMemory, readStopped, slotFor, isStopped, activityOf } from '../memory.mjs';
import { condition } from '../condition.mjs';

/** @import { PlanInput, WeekPlan, WeekRequest } from '../types.mjs' */

export const TODAY_LEAD_MIN = 60; // a session today starts at least this long after now
export const TODAY_END_HOUR = 22; // and ends by this hour; otherwise today has no session
export const TAPER_DAYS = 10; // a race within this many days: taper
export const WORN_RUN_MAX_MIN = 45; // worn-out shoes: longer runs move to the bike or elliptical
export const BREAK_IN_MIN = 30;
export const TAPER_SHARE = 0.8; // a run in the taper keeps this share of its usual length
export const TAPER_LONG_SHARE = 0.6; // and the long run this share
export const DAY_BEFORE_RACE = 1; // the rest day is this many days before the race
export const TOMORROW = 1; // tired: nothing hard from today (day 0) to this day
const EASE_SHARE = 0.8; // an eased hard session keeps this share of its length
const BREAK_IN_RUNS = 2; // the first runs in a new pair that stay short and easy
const RACE_HOUR = 8; // the hour a race-day note sits at
const MAX_TRIM_SHARE = 0.5; // the load trim takes at most this share of a session
const LATE_HOUR = 21; // a session ending at or after this hour is flagged as late

/**
 * Reads the request: { now, history, shoes?, newPairArrives?, raceDate?, calendar?, memory?, stopped?, rules?, dayKinds?,
 * carry?, queue?, doneToday?, dayOffsets? }. With rules, the home week is read as planContext reads it (homeContextOf).
 * @param {PlanInput} a
 * @returns {WeekRequest}
 */
export function parseRequest(a) {
  if (!a || typeof a !== 'object') throw new InputError('bad_request');
  const now = parseDT(a.now);
  const day = (v) => (v === undefined || v === null ? null : parseDay(String(v).slice(0, 10)));
  const shoes = a.shoes ? { boughtOn: day(a.shoes.boughtOn), startMiles: Number(a.shoes.startMiles ?? 0) } : null;
  if (shoes && (shoes.boughtOn === null || !Number.isFinite(shoes.startMiles))) throw new InputError('bad_shoes');
  const busy = (a.busy ?? a.calendar ?? []).map((b) => ({
    start: parseDT(b.start),
    end: parseDT(b.end),
    title: typeof b.title === 'string' ? b.title : null,
  }));
  const rules = readRules(a.rules);
  const dayKinds = readDayKinds(a.dayKinds);
  return {
    now,
    shoes,
    newPairArrives: day(a.newPairArrives),
    raceDate: day(a.raceDate),
    busy,
    memory: a.memory ?? null,
    history: a.history ?? null,
    stopped: a.stopped ?? null,
    rules,
    dayKinds,
    home: rules ? homeContextOf(a, { now, calendar: busy, rules, dayKinds }) : null,
  };
}

const HOME_EFFORT = 5; // a home strength session counts as steady

/** With rules: one strength session on every day at home still to train, at its first free time, and nothing on rest or out days. */
function homeBuild(req, base) {
  const h = req.home;
  const week = homeWeek(h);
  const minutes = req.rules.session.max;
  const sessions = week.days
    .filter((d) => d.focus !== null && !isDone(h, d.day))
    .map((d) => {
      const start = { mic: d.first, off: offOf(h, d.day) };
      return {
        date: d.day,
        activityType: 'TraditionalStrengthTraining',
        usualActivity: 'TraditionalStrengthTraining',
        minutes,
        effort: HOME_EFFORT,
        hour: hourOf(start),
        start,
        end: addUs(start, minutes * US_MIN),
        tags: [{ code: 'home_day', focus: d.focus }],
        fallbacks: d.fallbacks.map((mic) => ({ mic, off: start.off })),
      };
    });
  base.sig.plannedLoad = pyRound(pySum(sessions.map((s) => s.effort * s.minutes)));
  return { ...base, sessions, signals: base.sig, home: homeWeekView(h, week) };
}

/**
 * The week as sessions with the rules each one met (tags), before any wording.
 * `firstDay` is 0 for a week that starts today; the Python rules start tomorrow (1), which the golden tests use.
 * @param {WeekRequest} req
 * @param {number} [firstDay]
 * @returns {WeekPlan}
 */
export function build(req, firstDay = 0) {
  const k = buildContext(req);
  if (req.rules)
    return homeBuild(req, {
      sig: k.sig,
      condition: k.cond,
      memory: k.mem,
      memorySource: k.mem.given ? 'phone' : null,
      historySource: k.historySource,
      week: k.week,
      long: k.long,
    });
  const sessions = weekSessions(req, k, firstDay);
  // No more sessions than the week may have: the earliest ones stay. (The Python rules have no such limit.)
  if (firstDay === 0) keepToLimit(sessions, k);
  trimInProportion(sessions, k.sig);
  trimToLoadCap(sessions, k.sig);
  if (firstDay === 0) trimToMinutes(sessions, k);
  k.sig.plannedLoad = pyRound(sessionLoad(sessions));
  for (const s of sessions) placeSession(s, req);
  dropStopped(sessions, k);
  dropTooLate(sessions, k);
  return {
    sessions,
    signals: k.sig,
    condition: k.cond,
    memory: k.mem,
    memorySource: k.mem.given ? 'phone' : null,
    historySource: k.historySource,
    week: k.week,
    long: k.long,
  };
}

// What the week is built from: the history's signals and usual week, memory, stopped times and the shoes.
function buildContext(req) {
  const { now } = req;
  const [ws, days] = readHistory(req.history, now);
  const sig = signals(ws, days, now);
  const mem = readMemory(req.memory);
  const stopped = readStopped(req.stopped, mem);
  const week = usualWeek(ws, now);
  const cond = req.shoes ? condition(ws, req.shoes, now) : null;
  return {
    now,
    ws,
    sig,
    mem,
    stopped,
    week,
    cond,
    worn: Boolean(cond && cond.status === 'replace'),
    long: longDay(week),
    hasBike: ws.some((w) => w.activityType === 'Cycling'),
    tired: tiredSignals(sig),
    historySource: 'phone',
  };
}

// The usual week's sessions from `firstDay`, each with the rules it met. `w` carries what the days share: one eased
// session and the break-in runs.
function weekSessions(req, k, firstDay) {
  const w = { req, k, firstDay, eased: false, brokenIn: 0 };
  const sessions = [];
  for (let i = firstDay; i < firstDay + DAYS; i += 1) {
    const s = sessionOn(w, i);
    if (s) sessions.push(s);
  }
  return sessions;
}

function sessionOn(w, i) {
  const { req, k } = w;
  const day = dayOf(k.now) + i;
  const wd = weekdayOf(day);
  if (req.raceDate !== null && day === req.raceDate)
    return {
      date: day,
      activityType: 'Running',
      usualActivity: 'Running',
      minutes: 0,
      hour: RACE_HOUR,
      tags: [{ code: 'race_day' }],
      race: true,
    };
  if (req.raceDate !== null && day === req.raceDate - DAY_BEFORE_RACE) return null; // rest the day before the race
  const usual = k.week.get(wd);
  if (!usual) return null;
  const slot = slotFor(k.mem, wd, usual.activityType);
  if (i === 0 && atDay(day, k.now.off, slot ? slot.hour : usual.hour).mic < k.now.mic + TODAY_LEAD_MIN * US_MIN) return null; // too late for today
  if (isStopped(k.stopped, activityOf(usual.activityType), wd, slot ? slot.hour : usual.hour)) return null; // the person stopped this usual time
  const s = usualSession(day, usual, slot);
  if (wd === k.long) s.tags.push({ code: 'long_run' });
  taperSession(s, req, wd === k.long);
  easeSession(s, w, i);
  shoeSession(s, w);
  return s;
}

function usualSession(day, usual, slot) {
  const s = {
    date: day,
    activityType: usual.activityType,
    usualActivity: usual.activityType,
    minutes: usual.minutes,
    effort: usual.effort,
    hour: slot ? slot.hour : usual.hour,
    tags: [],
    usual: usual.label,
    label: slot ? slot.label : null,
  };
  if (slot) {
    s.basedOn = [slot.key]; // the memory keys this session rests on, so the phone can stop them when the person says no
    s.tags.push({ code: 'memory_slot', hour: s.hour });
  }
  return s;
}

function taperSession(s, req, isLong) {
  const daysToRace = req.raceDate !== null ? req.raceDate - s.date : null;
  if (daysToRace !== null && daysToRace > 0 && daysToRace <= TAPER_DAYS && s.activityType === 'Running') {
    s.minutes = Math.max(MIN_SESSION, pyRound(s.minutes * (isLong ? TAPER_LONG_SHARE : TAPER_SHARE)));
    s.tags.push({ code: 'taper', daysToRace });
  }
}

// The first hard session is eased; in a week that starts today, so is any other hard one today or tomorrow.
function easeSession(s, w, i) {
  if (w.k.sig.readiness !== 'normal' && (!w.eased || (w.firstDay === 0 && i <= TOMORROW)) && s.effort >= HARD_EFFORT) {
    s.minutes = Math.max(MIN_SESSION, pyRound(s.minutes * EASE_SHARE));
    s.effort = Math.min(s.effort, EASY_EFFORT);
    s.tags.push({ code: 'ease_off', signals: w.k.tired });
    w.eased = true;
  }
}

// Worn-out shoes move a long run to the bike or the elliptical; the first runs in a new pair are short and easy.
function shoeSession(s, w) {
  if (s.activityType !== 'Running') return;
  const arrived = w.req.newPairArrives !== null && s.date > w.req.newPairArrives;
  if (w.k.worn && !arrived && s.minutes > WORN_RUN_MAX_MIN) {
    s.activityType = w.k.hasBike ? 'Cycling' : 'Elliptical';
    s.tags.push({ code: 'worn_shoes_swap', percentLife: w.k.cond.percentLife, to: s.activityType });
  } else if (arrived && w.brokenIn < BREAK_IN_RUNS) {
    s.minutes = Math.min(s.minutes, BREAK_IN_MIN);
    s.effort = Math.min(s.effort, EASY_EFFORT);
    s.tags.push({ code: 'break_in' });
    w.brokenIn += 1;
  }
}

function keepToLimit(sessions, k) {
  const limit = sessionLimit(k.ws, k.week, k.now, k.mem);
  let kept = 0;
  for (let i = 0; i < sessions.length; i += 1) {
    if (sessions[i].race) continue;
    kept += 1;
    if (kept > limit) {
      sessions.splice(i, 1);
      i -= 1;
    }
  }
}

const sessionLoad = (rows) => pySum(rows.filter((s) => !s.race).map((s) => s.effort * s.minutes));
const isLongRun = (s) => s.tags.some((t) => t.code === 'long_run');

// Weekly load limit: shrink every session but the long run in proportion until the week fits.
function trimInProportion(sessions, sig) {
  const planned = sessionLoad(sessions);
  if (!(planned > sig.loadCap && sig.loadCap > 0)) return;
  const flex = sessions.filter((s) => !s.race && !isLongRun(s));
  const excess = planned - sig.loadCap;
  const flexLoad = sessionLoad(flex) || 1;
  for (const s of flex) {
    const cut = s.minutes * Math.min(MAX_TRIM_SHARE, excess / flexLoad);
    if (cut >= 1) {
      s.minutes = Math.max(MIN_SESSION, pyRound(s.minutes - cut));
      s.tags.push({ code: 'load_trim' });
    }
  }
}

// A second pass, so the week never leaves here over the limit: take a minute at a time from the longest session that is
// still above the shortest length, the long run last.
function trimToLoadCap(sessions, sig) {
  if (!(sig.loadCap > 0)) return;
  for (;;) {
    if (sessionLoad(sessions) <= sig.loadCap) break;
    if (!trimLongest(sessions)) break;
  }
}

// One minute off the longest session above the shortest length (the long run last); false when none is left to trim.
function trimLongest(sessions) {
  const open = sessions.filter((s) => !s.race && s.minutes > MIN_SESSION);
  const flex = open.filter((s) => !isLongRun(s));
  const pool = flex.length ? flex : open;
  if (!pool.length) return false;
  let longest = pool[0];
  for (const s of pool) if (s.minutes > longest.minutes) longest = s;
  longest.minutes -= 1;
  if (!longest.tags.some((t) => t.code === 'load_trim')) longest.tags.push({ code: 'load_trim' });
  return true;
}

// And never more minutes than the week may have: the same trim, then the last sessions go. (Not in the Python rules.)
function trimToMinutes(sessions, k) {
  const { limit } = minutesBudget(k.ws, k.now, k.mem, k.week);
  const total = () => sessions.reduce((sum, s) => sum + (s.race ? 0 : s.minutes), 0);
  while (limit !== null && total() > limit) {
    if (trimLongest(sessions)) continue;
    const booked = sessions.filter((s) => !s.race);
    if (booked.length <= 1) break;
    sessions.splice(sessions.lastIndexOf(booked[booked.length - 1]), 1);
  }
}

// Busy times: move a session to just after an overlapping event.
function placeSession(s, req) {
  const { now } = req;
  const length = Math.max(s.minutes, 1) * US_MIN;
  let start = atDay(s.date, now.off, s.hour);
  let end = addUs(start, length);
  for (const b of req.busy) {
    if (b.start.mic < end.mic && start.mic < b.end.mic) {
      start = { mic: b.end.mic, off: now.off };
      end = addUs(start, length);
      s.tags.push({ code: 'calendar_moved', to: clock(hourOf(start), minuteOf(start)) });
    }
  }
  if (hourOf(end) >= LATE_HOUR && !s.race) s.tags.push({ code: 'no_free_slot' });
  s.start = start;
  s.end = end;
}

// A session that a move or a swap put on a stopped usual time is left out as well.
function dropStopped(sessions, k) {
  const before = sessions.length;
  for (let i = sessions.length - 1; i >= 0; i -= 1) {
    const s = sessions[i];
    if (!s.race && isStopped(k.stopped, activityOf(s.activityType), weekdayOf(s.date), hourOf(s.start))) sessions.splice(i, 1);
  }
  if (sessions.length !== before) k.sig.plannedLoad = pyRound(sessionLoad(sessions));
}

// Today's session must still end by 22:00 after any move; if it cannot, today has none.
function dropTooLate(sessions, k) {
  const tooLate = sessions.findIndex((s) => !s.race && s.date === dayOf(k.now) && s.end.mic > atDay(s.date, k.now.off, TODAY_END_HOUR).mic);
  if (tooLate < 0) return;
  sessions.splice(tooLate, 1);
  k.sig.plannedLoad = pyRound(sessionLoad(sessions));
}
