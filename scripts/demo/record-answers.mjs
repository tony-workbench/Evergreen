// Records what the AI answers to the live demo's example sentences, as the app asks it: the app's own prompts, read from
// its Swift files, sent to the service the app calls "Claude", with the page's made-up person. Run it again when a prompt
// changes; the page only replays docs/demo/answers.mjs and never asks a model itself.
//
//   ANTHROPIC_API_KEY=... node scripts/demo/record-answers.mjs [another file to write]
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

// The page's own modules, by address: the type check stays out of the engine builds they load.
const part = (name) => import(new URL(`../../docs/demo/parts/${name}.mjs`, import.meta.url).href);
const { call } = await part('engines');
const { DAY, NOW, TODAY, clock24, hourWords, iso, isoDay, weekday } = await part('clock');
const { Phone } = await part('model');
const { minutes, suggestion, title } = await part('words');

const MODEL = 'claude-sonnet-5-6';
const ADDRESS = 'https://api.anthropic.com/v1/chat/completions';
const SENTENCES = [
  'Find me 45 minutes to run tonight',
  'Move Friday’s run to the afternoon',
  'What do you remember about me?',
  'Why Friday at 7 AM?',
];
const AGENTS = ['calendar', 'plan', 'week', 'memory', 'none'];
const MOST_STEPS = 6;
const MOST_TOKENS = 5120;

const source = (name) => readFileSync(new URL(`../../app/Evergreen/Agent/${name}.swift`, import.meta.url), 'utf8');
/** A multi-line string of a Swift file, without its indent. */
function prompt(name, variable) {
  const text = source(name).split(`static let ${variable} = """\n`)[1]?.split('\n        """')[0];
  if (!text) throw new Error(`${name}.swift has no ${variable}`);
  return text.replace(/^ {8}/gm, '');
}
/** The tools a Swift file defines: name, description and the texts they take. */
function tools(name) {
  return source(name)
    .split('ClosureTool(')
    .slice(1)
    .map((text) => {
      const [, tool] = text.match(/name:\s*"(\w+)"/);
      const [, description] = text.match(/description:\s*"([^"]+)"/);
      const takes = [...(text.match(/schema: ClosureTool\.strings\(\[(.*?)\]\)/s)?.[1] ?? '').matchAll(/"(\w+)": "([^"]+)"/g)];
      const properties = Object.fromEntries(takes.map(([, field, says]) => [field, { type: 'string', description: says }]));
      const parameters = { type: 'object', properties, required: Object.keys(properties), additionalProperties: false };
      return { type: 'function', function: { name: tool, description, parameters } };
    });
}

/**
 * One request as the app's ChatClient sends it to this service, which takes the answer's shape in the instructions only.
 *
 * @param {string} system - The instructions.
 * @param {object[]} messages - What was said so far.
 * @param {{schema?: object, given?: object[]}} [options] - The shape of the answer, or the tools it may use.
 * @returns {Promise<any>} The model's message.
 */
async function ask(system, messages, { schema, given } = {}) {
  const shape = schema && `\n\nAnswer with one JSON object and nothing else. It must fit this JSON Schema:\n${JSON.stringify(schema)}`;
  const body = {
    model: MODEL,
    messages: [{ role: 'system', content: system + (shape ?? '') }, ...messages],
    max_tokens: MOST_TOKENS,
    ...(schema && { reasoning_effort: 'low' }),
    ...(given && { tools: given }),
  };
  const response = await fetch(ADDRESS, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${process.env.ANTHROPIC_API_KEY}` },
    body: JSON.stringify(body),
  });
  if (!response.ok) throw new Error(`The service answered ${response.status}: ${await response.text()}`);
  return (await response.json()).choices[0].message;
}
const json = ({ content }) => JSON.parse(content.slice(content.indexOf('{'), content.lastIndexOf('}') + 1));

// The calendar agent (Agents/CalendarAgent.swift)

/** The engine's schema with every field to be answered, as `CalendarAgent.askSchema` makes it. */
function askSchema() {
  const schema = call('calendarIntentSchema');
  const limits = ['pattern', 'minimum', 'exclusiveMinimum', 'minItems', 'maxItems', 'uniqueItems'];
  /** @type {Record<string, any>} */
  const properties = Object.fromEntries(
    Object.entries(schema.properties).map(([name, field]) => {
      /** @type {any} */
      const one = Object.fromEntries(Object.entries(field).filter(([key]) => !limits.includes(key)));
      if (one.enum) one.enum = [...one.enum, 'none'];
      if (one.items) one.items = { ...one.items, pattern: undefined };
      const empty = one.enum ? '"none"' : ({ string: '""', array: '[]' }[one.type] ?? '0');
      return [name, { ...one, description: `${one.description ?? ''} Answer ${empty} when the sentence doesn't say.` }];
    }),
  );
  properties.more = {
    type: 'boolean',
    description: 'true when the sentence asks for a second, separate change after the first one; else false.',
  };
  return { ...schema, properties, required: Object.keys(properties).sort() };
}

async function calendar(sentence, phone) {
  const dates = Array.from({ length: 7 }, (_, ahead) => TODAY + ahead * DAY).map(
    (day, ahead) => `${isoDay(day)} ${weekday(day)}${[' (today)', ' (tomorrow)'][ahead] ?? ''}`,
  );
  const planned = phone.plan.map(
    (one) => `- id ${one.id}: ${one.activity}, ${weekday(one.start)} ${isoDay(one.start)} at ${clock24(one.start)}, ${minutes(one)} min`,
  );
  const system = [
    prompt('Agents/CalendarAgent', 'instructions'),
    `Now: ${iso(NOW)}.`,
    'Dates:',
    ...dates,
    'Planned workouts:',
    ...planned,
  ].join('\n');
  const answer = json(await ask(system, [{ role: 'user', content: sentence }], { schema: askSchema() }));
  const said = Object.entries(answer).filter(
    ([key, value]) => key !== 'more' && !['', 'none', 0, false].includes(value) && value?.length !== 0,
  );
  return { intent: Object.fromEntries(said) };
}

// The memory and plan agents (Agents/MemoryAgent.swift, Agents/PlanTalk.swift), with what their tools read

const nothing = (lines, none = '(nothing)') => (lines.length ? lines.join('\n') : none);
const reads = (phone) => ({
  memory_brief: () =>
    `Remembered:\n${phone.memory.lines.map((line, index) => `${index + 1}. ${line.text}`).join('\n')}\nStopped:\n(nothing)\n` +
    `Days that can be forgotten: ${Array.from({ length: 14 }, (_, index) => isoDay(TODAY - (14 - index) * DAY)).join(', ')}`,
  suggested_week: () => {
    const suggested = phone.sessions.map((one) => `- ${suggestion.statement(one)} ${suggestion.detail(one)}`);
    const planned = phone.plan.map((one) => `- ${title(one)}, ${weekday(one.start)} ${hourWords(one.start)}, ${minutes(one)} minutes.`);
    return `Suggested:\n${nothing(suggested)}\nOn the plan:\n${nothing(planned)}`;
  },
  workout_movements: () => '(none)',
  remembered: () => phone.memory.lines.map((line) => `- ${line.text}`).join('\n'),
  week_limits: () => {
    const calendarTimes = phone.busy.map(({ start, end }) => ({ start: iso(start), end: iso(end) }));
    const brief = call('planBrief', {
      now: iso(NOW),
      history: phone.history,
      memory: { rows: phone.memory.rows },
      calendar: calendarTimes,
    });
    return brief.lines.map((line) => `- ${line}`).join('\n');
  },
  shoes: () => "The person hasn't said when they started using their shoes, so the distance isn't known.",
});

async function talk(file, sentence, phone) {
  const messages = [{ role: 'user', content: sentence }];
  const given = tools(file);
  const read = reads(phone);
  for (let step = 0; step < MOST_STEPS; step += 1) {
    const message = await ask(prompt(file, 'system'), messages, { given });
    if (!message.tool_calls?.length) return { text: message.content.trim() };
    messages.push(message);
    for (const { id, function: tool } of message.tool_calls) {
      // The other tools ask the person to confirm a change, which none of the sentences is about.
      if (!read[tool.name]) throw new Error(`"${sentence}" was taken for a change: ${tool.name}`);
      messages.push({ role: 'tool', tool_call_id: id, content: read[tool.name]() });
    }
  }
  throw new Error(`"${sentence}" was not answered in ${MOST_STEPS} steps`);
}

const phone = new Phone(() => {});
phone.seed('ask');
const route = { type: 'object', properties: { agent: { type: 'string', enum: AGENTS } }, required: ['agent'], additionalProperties: false };
const answers = [];
for (const sentence of SENTENCES) {
  const { agent } = json(await ask(prompt('Router', 'system'), [{ role: 'user', content: sentence }], { schema: route }));
  const handled = { calendar, memory: talk.bind(null, 'Agents/MemoryAgent'), plan: talk.bind(null, 'Agents/PlanTalk') }[agent];
  if (!handled) throw new Error(`"${sentence}" went to "${agent}"`);
  const started = Date.now();
  answers.push({ sentence, agent, ...(await handled(sentence, phone)) });
  console.log(`${sentence} -> ${agent}, ${Math.round((Date.now() - started) / 100) / 10} s`);
}
const head = `// What ${MODEL} answered to the example sentences with the app's prompts, about the page's made-up person.\n// Written by scripts/demo/record-answers.mjs.\n`;
const file = process.argv[2] ?? fileURLToPath(new URL('../../docs/demo/answers.mjs', import.meta.url));
writeFileSync(file, `${head}export const answers = ${JSON.stringify(answers, null, 2)};\n`);
