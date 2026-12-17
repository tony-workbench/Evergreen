// The live demo's own rules (docs/demo/parts): the ones the app keeps in Swift, checked on the same cases, and what a typed
// sentence is taken for. The page itself is used in a browser by scripts/demo/check.py.
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { mkdtempSync, readFileSync, readdirSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { test } from 'node:test';
import { fileURLToPath } from 'node:url';

const demo = new URL('../../docs/demo/', import.meta.url);
const part = (name) => import(new URL(`parts/${name}.mjs`, demo).href);
const { DAY, HOUR, MINUTE, NOW, TODAY, clock } = await part('clock');
const { defendedSlot, dryWindow, freeTime } = await part('rules');
const { agentByWords, answerTyped, memoryCommand } = await part('typed');
const { Phone } = await part('model');
const { sha256 } = await part('host');
const { dayTitle, remembered } = await part('words');

const tomorrow = TODAY + DAY;
const at = (from, to) => ({ start: tomorrow + from * HOUR, end: tomorrow + to * HOUR });
const run = { start: tomorrow + 7 * HOUR, end: tomorrow + 7 * HOUR + 40 * MINUTE };

test('a workout goes right after the meeting on it, else right before it, else gets shorter', () => {
  const meeting = at(6.75, 7.75);
  assert.equal(defendedSlot(run, meeting, [meeting], NOW).start, meeting.end);
  const [lands, next] = [at(7.25, 8.25), at(8.25, 12)];
  const before = defendedSlot(run, lands, [lands, next], NOW);
  assert.ok(before.end <= lands.start && before.end - before.start === 40 * MINUTE);
  const [early, tight] = [at(5, 6.5), at(7, 12)];
  const shorter = defendedSlot(run, tight, [early, tight], NOW);
  assert.ok(shorter === null || shorter.end - shorter.start < 40 * MINUTE);
});

test('rain gives the first dry, free time of the day, or none', () => {
  const morning = (hour) => (hour < 12 ? 85 : 5);
  assert.equal(clock(dryWindow(run, morning, [], NOW).start), '12:00 PM');
  assert.equal(clock(dryWindow(run, morning, [at(12, 13)], NOW).start), '1:00 PM');
  assert.equal(
    dryWindow(run, () => 85, [], NOW),
    null,
  );
});

test('the free time around a suggestion is said only when it says something', () => {
  assert.equal(freeTime(run, []), null);
  const short = freeTime(run, [at(9, 10)]);
  assert.deepEqual([clock(short.from), clock(short.to)], ['6:00 AM', '9:00 AM']);
  assert.equal(freeTime(run, [at(7, 8)]), null);
});

test('a typed sentence goes where the app sends it without its AI', () => {
  for (const [sentence, agent] of [
    ['Find me 45 minutes to run tonight', 'calendar'],
    ['Move Friday’s run to the afternoon', 'calendar'],
    ['What do you remember about me?', 'memory'],
    ['Why Friday at 7 AM?', 'plan'],
    ['Plan my week', 'week'],
    ['Tell me a joke', 'none'],
  ])
    assert.equal(agentByWords(sentence), agent, sentence);
  assert.deepEqual(memoryCommand('Forget everything', []), { kind: 'everything' });
  assert.equal(memoryCommand('Don’t forget everything', []), null);
});

test('forgetting waits for a yes, then empties what is remembered', () => {
  const phone = new Phone(() => {});
  phone.seed('week');
  assert.ok(phone.memory.rows.length > 0);
  answerTyped('Forget everything', phone);
  assert.ok(phone.pending && phone.memory.rows.length > 0);
  phone.confirmPending();
  assert.equal(phone.memory.rows.length, 0);
  phone.rememberAgain();
  assert.ok(phone.memory.rows.length > 0);
});

test('nothing remembered is said in the engine’s own words', () => {
  const said = (kind, data, statement = 'raw') => remembered({ kind, data, statement });
  assert.equal(said('load', { ratioToUsual: 1 }), 'This week’s training is about your usual.');
  assert.equal(said('load', { ratioToUsual: 1.2 }), 'This week’s training is 20% above your usual.');
  assert.equal(said('load', { ratioToUsual: 0 }), 'You haven’t trained this week yet.');
  assert.equal(said('gear', { item: 'running shoes', km: 212.4 }), 'Your running shoes have 212 km on them.');
  const mix = 'Workouts by activity over the last 28 days: running 28, other 1.';
  assert.equal(said('mix', {}, mix), 'Your last 4 weeks: running 28 times, another kind once.');
  // Stopping a line lets another take its place, so each is stopped in turn until none is left.
  const phone = new Phone(() => {});
  phone.seed('week');
  const kinds = new Set();
  for (let [row] = phone.memory.rows; row; [row] = phone.memory.rows) {
    kinds.add(row.kind);
    if (row.kind !== 'training_place') assert.notEqual(remembered(row), row.statement);
    phone.stop(row.key);
  }
  assert.ok(kinds.has('load') && kinds.has('mix'));
});

test('a day has one name, in the list and in a sentence', () => {
  const phone = new Phone(() => {});
  phone.seed('week');
  const names = phone.memory.days.map(dayTitle);
  assert.equal(names[0], 'yesterday');
  assert.equal(new Set(names).size, 7);
  for (const day of phone.memory.days.slice(1)) assert.equal(memoryCommand(`Forget ${dayTitle(day)}`, [], phone.memory.days).day, day);
  const [yesterday] = phone.memory.days;
  assert.equal(memoryCommand('Forget last Tuesday', [], phone.memory.days).day, yesterday);
  phone.forgetDay(yesterday);
  assert.ok(!phone.memory.days.map(dayTitle).some((name) => ['yesterday', 'last Tuesday'].includes(name)));
  assert.equal(memoryCommand('Forget last Tuesday', [], phone.memory.days), null);
});

test('a week asked for says how many suggestions wait', () => {
  const phone = new Phone(() => {});
  phone.seed('week');
  const asked = () => {
    answerTyped('Plan my week', phone);
    return phone.ask.text;
  };
  assert.match(asked(), /6 suggestions are below\./);
  while (phone.suggestions.length > 1) phone.add(phone.top);
  assert.match(asked(), /1 suggestion is below\./);
  phone.addAll();
  assert.match(asked(), /Nothing new to suggest this week\.$/);
});

test('the answers are recorded from start to end, every reading tool included', () => {
  // Stands in for the service: a route, an intent, or every reading tool offered and then a sentence.
  const service = `globalThis.fetch = async (address, { body }) => {
    const { messages, tools } = JSON.parse(body);
    const asked = messages.find((one) => one.role === 'user').content;
    const read = messages.filter((one) => one.role === 'tool');
    if (read.some((one) => !one.content)) throw new Error('a tool read nothing');
    const agent = /remember/.test(asked) ? 'memory' : /^Why/.test(asked) ? 'plan' : 'calendar';
    const message = !tools
      ? { content: JSON.stringify({ agent, kind: 'add', activity: 'run', minutes: 45 }) }
      : read.length
        ? { content: 'Read ' + read.length }
        : { tool_calls: tools.filter((one) => !/^(stop|restore|forget)_/.test(one.function.name)).map((one, id) => ({ id, function: { name: one.function.name } })) };
    return { ok: true, json: async () => ({ choices: [{ message }] }) };
  };`;
  const folder = mkdtempSync(join(tmpdir(), 'evergreen-answers-'));
  try {
    const file = join(folder, 'answers.mjs');
    const script = fileURLToPath(new URL('../demo/record-answers.mjs', import.meta.url));
    const fake = `data:text/javascript,${encodeURIComponent(service)}`;
    const { status, stderr } = spawnSync(process.execPath, ['--import', fake, script, file], { encoding: 'utf8' });
    assert.equal(status, 0, stderr);
    const written = readFileSync(file, 'utf8');
    assert.equal(written.match(/"sentence"/g).length, 4);
    assert.match(written, /"agent": "calendar",\s+"intent"/);
    assert.equal(written.match(/"text": "Read \d"/g).length, 2);
  } finally {
    rmSync(folder, { recursive: true });
  }
});

test('a meeting is moved away from once, and Undo puts the workout back', () => {
  const phone = new Phone(() => {});
  phone.seed('meeting');
  const { start } = phone.plan[0];
  phone.landMeeting();
  assert.equal(clock(phone.clash.proposed.start), '7:45 AM');
  phone.moveOffMeeting();
  assert.equal(clock(phone.plan[0].start), '7:45 AM');
  phone.undoMove();
  assert.equal(phone.plan[0].start, start);
});

test('today’s strength is not suggested once today’s home workout is done', () => {
  const phone = new Phone(() => {});
  const today = (list) => list.filter((one) => one.start < TODAY + DAY);
  phone.seed('home');
  const before = phone.suggestions;
  assert.equal(today(before).length, 1);
  phone.finishHome();
  assert.deepEqual(phone.suggestions, before.slice(1));
  assert.equal(phone.top, before[1]);
  // A week planned again the same day holds none for today either.
  phone.planWeek();
  assert.deepEqual([today(phone.sessions).length, phone.sessions.length], [0, before.length - 1]);

  // Asked for straight after Finish, the sentence counts what is below it.
  phone.seed('home');
  phone.finishHome();
  answerTyped('plan my week', phone);
  const left = before.length - 1;
  assert.match(phone.ask.text, new RegExp(`so ${left} more strength sessions\\. ${left} suggestions are below`));

  // On the plan already, it moves to when it was done and the next one comes up.
  phone.seed('home');
  phone.addAll();
  phone.finishHome();
  assert.equal(phone.plan[0].end, NOW);
  assert.equal(phone.next.id, before[1].id);
});

test('the page’s SHA-256 is the standard one', () => {
  for (const text of ['', 'abc', 'é'.repeat(40), 'x'.repeat(200)])
    assert.equal(sha256(text), createHash('sha256').update(text).digest('hex'));
});

test('the movement pictures are the app’s', () => {
  const folder = new URL('movements/', demo);
  const names = readdirSync(folder);
  assert.ok(names.length > 0);
  for (const name of names)
    assert.ok(
      readFileSync(new URL(name, folder)).equals(readFileSync(new URL(`../../app/Evergreen/Resources/Movements/${name}`, import.meta.url))),
      name,
    );
});
