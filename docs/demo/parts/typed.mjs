// Reading a typed sentence without the AI, the way the app does when it can't be reached: Router.byWords, CalendarAgent.asked
// and MemoryCommand (app/Evergreen/Agent). The calendar engine then reads times and workouts by its own rules.
import { DAY, TODAY, WEEKDAYS, isoDay, weekdayIndex } from './clock.mjs';
import { dayTitle, suggestion } from './words.mjs';

const VERBS = 'cancel|drop|skip|take off|remove|scrap|ditch|call off|move|shift|push|bump|swap|reschedule|slide|put';
const CANCELS = [' cancel ', ' drop ', ' skip ', ' take off ', ' take it off', ' remove ', ' scrap ', ' ditch ', ' not doing ', " can't do ", ' cant do ', ' cannot do ', " won't do ", ' wont do ', ' call off ']; // prettier-ignore
const MOVES = [' move ', ' shift ', ' push ', ' bump ', ' swap ', ' reschedule ', ' slide ', ' put the ', ' put my '];
const NOT = "\\b(?:don't|dont|do not|never|not|won't|shouldn't)";
const TAKEN_BACK = new RegExp(`${NOT}(?: \\w+){0,3} (?:${VERBS})\\b`, 'g');
const NOT_FORGET = new RegExp(`${NOT}(?: \\w+){0,4} (?:forget|delete|erase|wipe|remove|clear|stop)\\b`);
const STOPS = ['stop remembering', 'stop planning', 'stop using', 'stop suggesting', "don't plan", 'dont plan', 'do not plan', 'no more'];
const EVERYTHING =
  /^(?:(?:can|could|would) you )?(?:please )?(?:forget|delete|erase|wipe|remove|clear) (?:everything(?: you know)?|all you know|all that you know|what you know|all of it|all (?:of )?my data|your memory of me)(?: about me| from your memory)?(?: please)?$/;

const lower = (sentence) => ` ${sentence.toLowerCase().replaceAll('’', "'")} `;
const hasAny = (said, words) => words.some((word) => said.includes(word));

function change(said) {
  const rest = said.replace(TAKEN_BACK, ' ');
  const asked = hasAny(rest, CANCELS) || hasAny(rest, MOVES);
  return { asked, declined: rest !== said && !asked };
}

/** Which agent a sentence is for, by a few of its words. */
export function agentByWords(sentence) {
  const said = lower(sentence);
  if (hasAny(said, ['remember', 'forget', 'stop using', 'know about me', 'learned about'])) return 'memory';
  if (hasAny(said, ['plan my week', 'replan', 'plan the week', 'whole schedule', 'fresh plan'])) return 'week';
  const { asked, declined } = change(said);
  if (asked || declined) return 'calendar';
  if (hasAny(said, [' find ', ' minutes', ' min ', ' add ', 'schedule', ' book ', 'racing', 'marathon', ' race '])) return 'calendar';
  const training = [
    'why',
    ' week',
    'should i',
    'how hard',
    'what should',
    'shoes',
    'trainers',
    'overdoing',
    ' hurt',
    ' pain',
    ' sore',
    'injur',
  ];
  return hasAny(said, training) ? 'plan' : 'none';
}

/** What a sentence asks to forget or stop, to be confirmed on its card; null when it is about something else. */
export function memoryCommand(sentence, rows, days = []) {
  const said = lower(sentence);
  if (NOT_FORGET.test(said)) return null;
  const day = WEEKDAYS.findIndex((name) => new RegExp(`\\b${name.toLowerCase()}s?\\b`).test(said));
  if (hasAny(said, STOPS)) return stopDay(said, day, rows);
  if (!/ (?:forget|delete|erase|wipe|remove|clear) /.test(said)) return null;
  const aboutMemory = hasAny(said, ['remember', 'memory', 'you know', 'know about me', 'learned', 'learnt', 'my data', 'about me']);
  if (!aboutMemory && !said.includes(' forget ')) return null;
  if (
    EVERYTHING.test(
      said
        .replace(/[^\w' ]/g, ' ')
        .trim()
        .replace(/\s+/g, ' '),
    )
  )
    return { kind: 'everything' };
  if (day >= 0 && /morning|afternoon|evening| every | usual|days /.test(said)) return stopDay(said, day, rows);
  const back = said.includes(' yesterday') ? 1 : day >= 0 && 1 + ((weekdayIndex(TODAY - DAY) - day + 7) % 7);
  if (back) {
    // The latest such day before today, and only that one: with nothing kept for it, there is nothing to forget.
    const named = isoDay(TODAY - back * DAY);
    return days.includes(named) ? { kind: 'day', day: named, title: dayTitle(named) } : null;
  }
  return aboutMemory || said.includes('everything') ? { kind: 'which' } : null;
}

function stopDay(said, day, rows) {
  const part = ['morning', 'afternoon', 'evening'].find((name) => said.includes(name));
  const hours = { morning: [0, 11], afternoon: [12, 16], evening: [17, 23] }[part] ?? [0, 23];
  const matching = rows.filter(
    ({ kind, data }) => kind === 'usual_slot' && data.weekday === day && data.hour >= hours[0] && data.hour <= hours[1],
  );
  if (!matching.length) return null;
  return { kind: 'stop', keys: matching.map((row) => row.key), title: `${WEEKDAYS[day]}${part ? ` ${part}` : ''}s` };
}

/** Answers a typed sentence on Today. */
export function answerTyped(sentence, phone) {
  const pending = memoryCommand(sentence, phone.memory.rows, phone.memory.days);
  if (pending) return phone.askToForget(pending);
  const agent = agentByWords(sentence);
  if (agent === 'calendar' && change(lower(sentence)).declined)
    return phone.answer('Calendar', 'I left it as it is. What would you like me to do instead?');
  if (agent === 'calendar') return phone.askCalendar(sentence);
  if (agent === 'memory') {
    const lines = phone.memory.lines.slice(0, 3).map((line) => line.text);
    return phone.answer('Memory', lines.join(' ') || 'Nothing yet. I learn your routine from your workouts.');
  }
  if (agent === 'plan') {
    const top = phone.top;
    return phone.answer('Plan', top ? `${suggestion.statement(top)} ${suggestion.detail(top)}` : 'Nothing new to suggest this week.');
  }
  if (agent === 'week') {
    phone.planWeek();
    const open = phone.suggestions.length;
    const below = `${open === 1 ? '1 suggestion is' : `${open} suggestions are`} below. Add the ones you want.`;
    return phone.answer('Plan', `${phone.summary} ${open ? below : 'Nothing new to suggest this week.'}`.trim());
  }
  return phone.answer('Evergreen', 'That’s not something I do. I plan your training, keep it on your calendar and remember your routine.');
}
