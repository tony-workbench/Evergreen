// The app's sentences, as its own files write them (SuggestionWords, ClashWords, RainWords, PlacementWords, ActionCopy,
// RowWords, VolumeWords in app/Evergreen).
import { DAY, HOUR, TODAY, WEEKDAYS, bareHour, clock, dayStart, hourWords, isoDay, parse, span, timeWords, weekday } from './clock.mjs';

const TITLES = {
  run: 'Run',
  long_run: 'Long run',
  walk: 'Walk',
  strength: 'Strength',
  yoga: 'Yoga',
  ride: 'Ride',
  swim: 'Swim',
  stretch: 'Stretch',
};
const NOUNS = { strength: 'strength session', yoga: 'yoga session', stretch: 'stretch session' };
const VERBS = {
  run: 'run',
  long_run: 'run',
  walk: 'walk',
  strength: 'lift',
  yoga: 'do yoga',
  ride: 'ride',
  swim: 'swim',
  stretch: 'stretch',
};

export const title = (slot) => slot.title ?? TITLES[slot.activity] ?? 'Workout';
export const noun = (slot) => NOUNS[slot.activity] ?? title(slot).toLowerCase();
export const minutes = (slot) => Math.round((slot.end - slot.start) / 60000);

const dayWord = (time, now) => {
  const ahead = (dayStart(time) - dayStart(now)) / DAY;
  return ahead === 0 ? 'today' : ahead === 1 ? 'tomorrow' : `on ${weekday(time)}`;
};
/** "today", "tonight", "tomorrow" or "Friday". */
export const when = (time, now) => {
  const word = dayWord(time, now).replace('on ', '');
  return word === 'today' && time - dayStart(time) >= 17 * HOUR ? 'tonight' : word;
};

export const suggestion = {
  statement: (slot) => `${title(slot)}, ${weekday(slot.start)} at ${timeWords(slot.start)}.`,
  detail: (slot) => {
    const usual = slot.reason.startsWith('Your usual');
    const rest = usual ? slot.reason.split('. ').slice(1).join('. ') : slot.reason;
    return [`${minutes(slot)} minutes${usual ? ', as usual' : ''}.`, rest].filter(Boolean).join(' ');
  },
};

export const free = {
  text: ({ from, to, earlier, after }) =>
    earlier && after
      ? `Between your ${hourWords(earlier.start)} and ${hourWords(after.start)} meetings`
      : `Free ${span(from, to)} ${weekday(from)}`,
  detail: ({ earlier, after }) =>
    [
      earlier ? `Before it, you’re busy until ${clock(earlier.end)}.` : 'Nothing on your calendar before it that day.',
      after ? `After it, you’re busy from ${clock(after.start)}.` : 'Nothing on your calendar after it that day.',
    ].join(' '),
};

export const clash = {
  headline: ({ slot, proposed }, now) => {
    const what = `A meeting lands on your ${noun(slot)} ${dayWord(slot.start, now)}.`;
    if (!proposed) return `${what} No time near it is free. Keep it?`;
    const shorter = minutes(proposed) < minutes(slot) ? `, ${minutes(proposed)} minutes` : '';
    return `${what} Move it to ${clock(proposed.start)}${shorter}?`;
  },
  detail: ({ slot, meeting }) =>
    `Your ${noun(slot)} is at ${clock(slot.start)}. The meeting is from ${clock(meeting.start)} to ${clock(meeting.end)}.`,
};

export const rain = {
  headline: ({ slot, window }, now) => {
    const choice = window ? `Move to ${hourWords(window.start).replace(' ', '\u00a0')}, or go indoors?` : 'Go indoors, or keep it?';
    return `Rain at ${bareHour(slot.start)} ${dayWord(slot.start, now)}. ${choice}`;
  },
  detail: ({ slot, chance }) => `${chance}% chance of rain during your ${noun(slot)}.`,
};

export const placementLine = (block) => `${block.title}, ${weekday(block.start)} ${span(block.start, block.end)}.`;
export const placementBadge = (block) => ({ moved: 'Moved', resized: 'New length', cancelled: 'Cancelled' })[block.status];

const dayClock = (time) => `${weekday(time).slice(0, 3)} ${clock(time)}`;
const COUNTS = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven'];
export const moved = {
  headline: ({ before, after }) => (minutes(after) < minutes(before) ? 'Made it fit' : 'Saved your workout'),
  change: ({ before, after }) => [
    dayClock(before.start),
    dayClock(after.start) + (minutes(after) < minutes(before) ? `, ${minutes(after)} min` : ''),
  ],
  reason: ({ before, after, picked }) =>
    picked
      ? 'You picked this time.'
      : `A meeting landed on your ${weekday(before.start)} workout. ${clock(after.start)} is your next open time.`,
  keep: (count) => `Still ${COUNTS[count] ?? count} this week. You’re on track.`,
};

export const weekLine = (planned, done) =>
  `This week: ${planned} planned, ${done} done. ${done === 0 ? 'Let’s grow.' : done < planned ? 'Growing nicely!' : 'Fully grown. You did it!'}`;

const hourAt = (hour) => hourWords(hour * HOUR);
export const oneDecimal = (value) => String(Math.round(value * 10) / 10);
/** A day memory can forget, `YYYY-MM-DD`, as "yesterday" or "last Monday": the latest one before today. */
export const dayTitle = (day) => (day === isoDay(TODAY - DAY) ? 'yesterday' : `last ${weekday(parse(day))}`);

/** Within this many percent of the usual, the week's training is "about your usual". */
const USUAL_LOAD = 5;
function load(ratio) {
  if (ratio === 0) return 'You haven’t trained this week yet.';
  const percent = Math.round(Math.abs(ratio - 1) * 100);
  if (percent < USUAL_LOAD) return 'This week’s training is about your usual.';
  return `This week’s training is ${percent}% ${ratio > 1 ? 'above' : 'below'} your usual.`;
}

/** "Workouts by activity over the last 28 days: running 28, yoga 1." as "Your last 4 weeks: running 28 times, yoga once." */
function byActivity(statement) {
  const [, days, counts] = statement.match(/^Workouts by activity over the last (\d+) days: (.+)\.$/) ?? [];
  if (!days) return statement;
  const list = counts.split(', ').map((part) => {
    const [, name, count] = part.match(/^(.+) (\d+)$/);
    return `${name.toLowerCase() === 'other' ? 'another kind' : name} ${count === '1' ? 'once' : `${count} times`}`;
  });
  return `Your last ${days % 7 ? `${days} days` : `${days / 7} weeks`}: ${list.join(', ')}.`;
}

/** A remembered row as the app says it. */
export function remembered(row) {
  const { data } = row;
  switch (row.kind) {
    case 'usual_slot':
      return `You usually ${VERBS[data.activity] ?? 'do a workout'} ${WEEKDAYS[data.weekday]} around ${hourAt(data.hour)}.`;
    case 'weekly_volume':
      return data.workoutsPerWeek < 1
        ? 'You do less than one workout a week.'
        : `You do about ${oneDecimal(data.workoutsPerWeek)} workouts a week.`;
    case 'load':
      return load(data.ratioToUsual);
    case 'mix':
      return byActivity(row.statement);
    case 'gear':
      return `Your ${data.item ?? 'gear'} have ${Math.round(data.km)} km on them.`;
    case 'sleep':
      return `You’ve slept about ${oneDecimal(data.hours7d)} hours a night this week.`;
    case 'resting_hr':
      return `Your resting heart rate is ${Math.round(data.bpm7d)} bpm this week.`;
    default:
      return row.statement;
  }
}
/** A few words for "I won’t plan around …". */
export function rowTitle(row) {
  const { data } = row;
  if (row.kind === 'usual_slot')
    return `${WEEKDAYS[data.weekday]} ${hourAt(data.hour)} ${TITLES[data.activity]?.toLowerCase() ?? 'workout'}s`;
  return (
    {
      weekly_volume: 'your workouts per week',
      load: 'your training load',
      gear: `your ${data.item ?? 'gear'}`,
      sleep: 'your sleep',
      resting_hr: 'your resting heart rate',
      training_place: 'training at home',
    }[row.kind] ?? 'that'
  );
}
export const usualTime = (activity, hour) => `You usually ${VERBS[activity]} at ${hourAt(hour)}.`;
/** Where a remembered usual time comes from. */
export const support = ({ data }) => `Seen in ${data.weeksSeen} of the last ${data.weeksTotal} weeks.`;
/** The weekly count and the count by activity, said once. */
export function volume(perWeek, byActivity) {
  const parts = Object.entries(byActivity).map(([activity, count]) => [{ run: 'running', walk: 'walking' }[activity] ?? activity, count]);
  const total = `You do about ${oneDecimal(perWeek)} workouts a week`;
  if (parts.length === 1) return `${total}, all of them ${parts[0][0]}.`;
  return `${total}: in the last 4 weeks, ${parts.map(([name, count]) => `${count} ${name}`).join(' and ')}.`;
}
