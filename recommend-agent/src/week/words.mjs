// The words of a week: each session's reasons, the summary, the optional extras and the sources behind the rules.
import { labelOf } from '../memory.mjs';
import { WEEKDAY_NAMES, weekdayOf, clock, dayOf, WEEKDAYS } from '../pytime.mjs';
import { FOCUS_WORDS } from '../homeweek.mjs';
import { TAPER_DAYS } from './build.mjs';
import { workoutIdeas } from '../data.mjs';
import { tiredSignals } from './signals.mjs';

/** @import { Citation, PlannedSession, Reason, Suggestion, WeekPlan, WeekRequest } from '../types.mjs' */

const LIGHT_LOAD_RATIO = 0.9; // the last 7 days below this share of usual: a light week
const HEAVY_LOAD_RATIO = 1.1; // above this share: a heavy week
export const NOUN = {
  Running: 'run',
  Cycling: 'bike ride',
  Elliptical: 'elliptical session',
  Walking: 'walk',
  Yoga: 'yoga',
  FunctionalStrengthTraining: 'strength session',
  TraditionalStrengthTraining: 'strength session',
};
const COUNT = [null, 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven'];
const plural = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;
/**
 * @param {string} activity an Apple Health workout type
 * @returns {string}
 */
export const nounOf = (activity) => NOUN[activity] ?? String(activity).toLowerCase();
// The word a person reads: an activity the list does not name goes by the memory row's label, else a plain name of its type.
const wordOf = (s) => NOUN[s.usualActivity ?? s.activityType] ?? s.label ?? labelOf(s.usualActivity ?? s.activityType);

const TIRED_WORDS = { sleep: 'you have been sleeping less than usual', resting_hr: 'your resting heart rate is higher than usual' };
const tiredWords = (list) =>
  list
    .map((k) => TIRED_WORDS[k])
    .filter(Boolean)
    .join(' and ') || 'your body needs a lighter day';

const withArticle = (words) => `${/^[aeiou]/i.test(words) ? 'an' : 'a'} ${words}`;

// A rule as a sentence of its own, or as the part after "Your usual Tuesday run, ...".
function wording(tag, s) {
  const weekday = WEEKDAY_NAMES[weekdayOf(s.date)];
  const noun = wordOf(s);
  const machine = tag.to === 'Cycling' ? 'bike' : 'elliptical';
  switch (tag.code) {
    case 'usual':
      return { whole: `Your usual ${weekday} ${noun}.` };
    case 'memory_slot':
      return { whole: `Your usual ${weekday} ${clock(tag.hour)} ${noun}.` };
    case 'long_run':
      return { part: 'the longest of your week', whole: 'It is your longest run of the week.' };
    case 'taper':
      return { part: `kept shorter because your race is ${plural(tag.daysToRace, 'day')} away` };
    case 'ease_off':
      return { part: `kept short and easy because ${tiredWords(tag.signals ?? [])}` };
    case 'worn_shoes_swap':
      return {
        part: `moved to the ${machine} because your running shoes are nearly worn out`,
        whole: `Your running shoes are nearly worn out, so this one moves to the ${machine}.`,
      };
    case 'break_in':
      return { whole: 'A short, easy run to break in your new shoes.' };
    case 'load_trim':
      return { part: 'kept short so this week stays close to your normal' };
    case 'calendar_moved':
      return { part: `moved to ${tag.to} because your calendar is busy before that` };
    case 'no_free_slot':
      return { whole: 'It ends late because the rest of that day is full, so skip it if that is too late.' };
    case 'race_day':
      return { whole: 'Race day. Rest and fuel.' };
    case 'home_day':
      return { whole: `${weekday} is a day at home, so it has ${withArticle(FOCUS_WORDS[tag.focus] ?? 'full-body')} strength session.` };
    default:
      return { whole: '' };
  }
}

/**
 * The reasons of a session: [{ code, text }], one per rule it met, or the single reason `usual`. Each text is a whole sentence.
 * @param {PlannedSession} s
 * @returns {Reason[]}
 */
export function sessionReasons(s) {
  const tags = s.tags.length ? s.tags : [{ code: 'usual' }];
  const weekday = WEEKDAY_NAMES[weekdayOf(s.date)];
  const noun = wordOf(s);
  return tags.map((t, i) => {
    const w = wording(t, s);
    const text =
      i === 0 && w.part
        ? `Your usual ${weekday} ${noun}, ${w.part}.`
        : (w.whole ?? `${w.part.slice(0, 1).toUpperCase()}${w.part.slice(1)}.`);
    return { code: t.code, text };
  });
}
/**
 * @param {Reason[]} reasons
 * @returns {string}
 */
export const sentence = (reasons) => [...new Set(reasons.map((r) => r.text))].join(' ');

const SAFE_KINDS = ['strides', 'shakeout', 'mobility', 'drills', 'walk'];
const DEFAULT_MIN = { strides: 6, shakeout: 15, mobility: 10, drills: 10, walk: 15 };
const ADDON_EFFORT = 3.0;
const MAX_SUGGESTIONS = 2;

function phases(req, plan, firstDay) {
  const ph = new Set(['any']);
  const first = dayOf(req.now) + firstDay;
  if (req.raceDate !== null && req.raceDate - first > 0 && req.raceDate - first <= TAPER_DAYS) {
    ph.add('taper');
    ph.add('race week');
  }
  if (plan.condition && plan.condition.status === 'replace') ph.add('worn shoes');
  if (req.newPairArrives !== null) ph.add('new shoes');
  return ph;
}

function why(idea, req) {
  const out = req.raceDate !== null ? req.raceDate - dayOf(req.now) : null;
  const lead = {
    taper: out !== null ? `Your race is ${out} days out` : "You're tapering",
    'race week': out !== null ? `Race week: your race is ${out} days out` : 'Race week',
    'new shoes': req.newPairArrives !== null ? `Your new pair arrives ${WEEKDAYS[weekdayOf(req.newPairArrives)]}` : 'New shoes',
    'worn shoes': 'Your shoes are worn out',
    any: 'An easy add-on',
  }[idea.phase];
  const when = idea.when.slice(0, 1).toLowerCase() + idea.when.slice(1).replace(/\.+$/, '');
  return `${lead}; ${idea.source} suggests it ${when}. Optional, and it fits in your week.`;
}

/**
 * Optional extras from the bundled expert ideas, filtered by rules, at most two, never booked.
 * @param {WeekRequest} req
 * @param {WeekPlan} plan
 * @param {string[]} ids the sessions' ids, in the plan's order
 * @param {number} [firstDay]
 * @returns {Suggestion[]}
 */
export function suggestions(req, plan, ids, firstDay = 0) {
  const sig = plan.signals;
  let headroom = sig.loadCap - sig.plannedLoad;
  const ph = phases(req, plan, firstDay);
  const worn = Boolean(plan.condition && plan.condition.status === 'replace');
  const runs = plan.sessions
    .map((s, i) => /** @type {[string, PlannedSession]} */ ([ids[i], s]))
    .filter(([, s]) => s.activityType === 'Running' && !s.race);
  const rank = (x) => (x.phase === 'any' ? 2 : 0) + (x.kind === 'mobility' ? 1 : 0);
  const ideas = workoutIdeas()
    .map((idea, i) => ({ idea, i }))
    .sort((a, b) => rank(a.idea) - rank(b.idea) || a.i - b.i)
    .map(({ idea }) => idea);
  const out = [];
  const used = new Set();
  for (const idea of ideas) {
    if (out.length >= MAX_SUGGESTIONS) break;
    const { kind } = idea;
    if (!SAFE_KINDS.includes(kind) || idea.intensity === 'hard' || !ph.has(idea.phase) || used.has(kind)) continue;
    const minutes = Math.trunc(idea.minutes || DEFAULT_MIN[kind]);
    if (minutes > 30 || ADDON_EFFORT * minutes > headroom) continue;
    let attach = null;
    if (['strides', 'shakeout', 'drills'].includes(kind)) {
      let ok = runs.filter(
        ([, s]) => !(worn && req.newPairArrives !== null && s.date <= req.newPairArrives) && !(worn && req.newPairArrives === null),
      );
      if (kind === 'shakeout' && req.raceDate !== null) ok = ok.filter(([, s]) => s.date === req.raceDate - 2);
      if (!ok.length) continue;
      attach = kind === 'strides' ? ok[ok.length - 1] : ok[0];
    }
    out.push({
      id: idea.id,
      title: idea.title,
      kind,
      activityType: idea.activityType,
      minutes,
      when: attach ? `after your ${WEEKDAYS[weekdayOf(attach[1].date)]} run` : idea.when,
      attachTo: attach ? attach[0] : null,
      why: why(idea, req),
      source: { title: idea.sourceTitle, name: idea.source },
      quote: idea.quote,
      optional: true,
    });
    used.add(kind);
    headroom -= ADDON_EFFORT * minutes;
  }
  return out;
}

/**
 * An expert source behind a rule the session met (taper, worn shoes, break-in), when the bundled ideas hold one.
 * @param {PlannedSession} s
 * @returns {Citation[]}
 */
export function citations(s) {
  const codes = s.tags.map((t) => t.code);
  const want = [
    ...(codes.includes('taper') ? ['taper'] : []),
    ...(codes.includes('worn_shoes_swap') ? ['worn shoes'] : []),
    ...(codes.includes('break_in') ? ['new shoes'] : []),
  ];
  const out = [];
  for (const phase of want) {
    const hit = workoutIdeas().find((i) => i.phase === phase || (phase === 'worn shoes' && i.kind === 'cross-training'));
    if (hit) out.push({ source: `${hit.sourceTitle} (${hit.source})`, passage: hit.quote });
  }
  return out;
}

/**
 * The week's summary as [{ code, text }].
 * @param {WeekPlan} plan
 * @returns {Reason[]}
 */
export function summaryReasons(plan) {
  const sig = plan.signals;
  if (plan.home) {
    // Only what is still to do: today's session, once done, is no longer part of it.
    const done = plan.home.days.some((d) => d.done);
    const n = plan.home.days.filter((d) => d.focus && !d.done).length;
    const more = done ? 'more ' : '';
    return [
      {
        code: 'home_week',
        text:
          plan.home.note ??
          `This week has ${plural(n, `${more}day`)} at home with time to train, so ${plural(n, `${more}strength session`)}.`,
      },
    ];
  }
  const out = [loadReason(plan)];
  const tired = tiredSignals(sig);
  if (tired.length) out.push({ code: 'readiness_ease', text: `Take it easier for now, because ${tiredWords(tired)}.` });
  const swaps = plan.sessions.filter((s) => s.tags.some((t) => t.code === 'worn_shoes_swap')).length;
  if (swaps)
    out.push({
      code: 'worn_shoes',
      text: `${swaps === 1 ? 'One long run moves' : `${COUNT[swaps] ?? 'Several'} long runs move`} off the road while your shoes are worn out.`,
    });
  return out;
}

// How the last 7 days compare with the usual week, as the summary's first reason.
function loadReason(plan) {
  const sig = plan.signals;
  if (!plan.sessions.length)
    return { code: 'no_history', text: 'Nothing is planned yet because there is not enough recent history to see your usual week.' };
  if (sig.loadRatio === null) return { code: 'load_unknown', text: 'This week follows your usual pattern.' };
  if (sig.loadRatio < LIGHT_LOAD_RATIO) {
    const trimmed = plan.sessions.some((s) => s.tags.some((t) => t.code === 'load_trim'));
    return {
      code: 'load_light',
      text: trimmed
        ? 'Last week was lighter than usual, so this week builds back up gently.'
        : 'A lighter week than usual, so there is room to build.',
    };
  }
  if (sig.loadRatio > HEAVY_LOAD_RATIO)
    return { code: 'load_heavy', text: 'A heavier week than usual, so this week stays close to your normal.' };
  return { code: 'load_normal', text: 'Last week was close to your normal, so this week keeps your usual pattern.' };
}
