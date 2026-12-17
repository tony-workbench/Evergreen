// Today, top to bottom as in the app (app/Evergreen/Views/Today): the hero with what is asked or suggested, the week, the
// plan, "What I remember", and Ask Evergreen pinned at the bottom.
import { answers } from '../answers.mjs';
import { DAY, TODAY, clock, dayStart, hourOf, timeWords, weekday } from './clock.mjs';
import { h } from './dom.mjs';
import { pine } from './pine.mjs';
import { skyAt, skyPicture } from './sky.mjs';
import { weekCalendar } from './week-calendar.mjs';
import * as words from './words.mjs';

const PICTURE = 190;
const WIDTH = 390;
/** The hours the busy bars show: 7 in the morning to 10 at night. */
const STRIP = [7, 22];
const FOCUS = {
  full: 'full-body',
  lower: 'lower-body',
  upper: 'upper-body',
  full_lower: 'full-body, more legs',
  full_upper: 'full-body, more upper body',
};

/** @returns {HTMLElement} The filled button. */
export const primary = (label, click, more = {}) => h('button.primary', { click, type: 'button', ...more }, label);
export const ghost = (label, click, more = {}) => h('button.ghost', { click, type: 'button', ...more }, label);
export const quiet = (label, click, more = {}) => h('button.quiet', { click, type: 'button', ...more }, label);

/** A screen's one message: the headline on the sky of its hour, the buddy on the hills, and what answers it below. */
function scene({ headline, sky, size = 'question', compact = false, mood = 'standing', openMemory }, ...content) {
  const height = PICTURE * (compact ? 0.7 : 1);
  const buddy = mood === 'walking' ? h('div.buddy', {}, pine(mood)) : h('button.buddy', { click: openMemory, type: 'button', 'aria-label': 'Pine buddy: opens What I remember' }, pine(mood)); // prettier-ignore
  return h(
    `section.scene.sky-${sky}${compact ? '.compact' : ''}`,
    { 'aria-live': 'polite' },
    h('div.stage', {}, h(`h2.${size}`, { 'data-id': 'headline', tabindex: -1 }, headline), skyPicture(sky, WIDTH, height), buddy),
    h('div.under', {}, content),
  );
}

/**
 * Today, for the phone's state.
 *
 * @param {import('./model.mjs').Phone} phone - What the app holds.
 * @param {any} ui - What is open on screen, and `open(sheet)`, `say(sentence)` and `justAdded`.
 * @returns {HTMLElement[]} The scrolling page and the bar under it.
 */
export function today(phone, ui) {
  const page = h(
    'div.page',
    { 'data-id': 'today' },
    hero(phone, ui),
    h(
      'div.rest',
      {},
      notes(phone),
      homeRow(phone),
      week(phone, ui),
      plan(phone, ui),
      quiet('What I remember', () => ui.open('memory'), { class: 'quiet small' }),
    ),
  );
  const start =
    phone.workout &&
    !phone.homeDone &&
    h(
      'div.pinned',
      {},
      primary('Start today’s workout', () => ui.open('workout'), { class: 'primary tall', 'data-id': 'start' }),
    );
  return [page, h('div.bar', {}, start, askBar(ui))];
}

function hero(phone, ui) {
  const about = (time) => (time ? skyAt(time) : skyAt(phone.now));
  const base = { mood: ui.mood, openMemory: () => ui.open('memory') };
  if (phone.pending) return pendingCard(phone, { ...base, sky: about(), compact: true });
  if (phone.placement) return placementCard(phone, { ...base, sky: about(phone.placement.proposed[0]?.start), compact: true });
  if (phone.ask?.working)
    return scene(
      { ...base, headline: 'Working on it…', size: 'hero', sky: about(), mood: 'walking' },
      ghost('Cancel', () => ui.cancel()),
    );
  if (phone.ask)
    return scene(
      { ...base, headline: phone.ask.who, size: 'hero', sky: about(), compact: true },
      h('p', {}, phone.ask.text),
      ghost('Done', () => phone.dismiss()),
    );
  if (phone.clash) return clashCard(phone, ui, { ...base, sky: about(phone.clash.slot.start) });
  if (phone.rain) return rainCard(phone, { ...base, sky: 'rain' });
  if (phone.move) return moveCard(phone, ui, { ...base, sky: about(phone.move.after.start) });
  const suggested = ui.justAdded ?? phone.top;
  if (suggested) return suggestionCard(phone, ui, suggested, { ...base, sky: about(suggested.start) });
  return nextCard(phone, ui, { ...base, sky: about(phone.next?.start) });
}

const pair = (...buttons) => h('div.pair', {}, buttons);

function clashCard(phone, ui, look) {
  const { clash } = phone;
  return scene(
    { ...look, headline: words.clash.headline(clash, phone.now) },
    h('p.muted', {}, words.clash.detail(clash)),
    clash.proposed && primary('Move', () => phone.moveOffMeeting(), { 'data-id': 'move' }),
    pair(
      ghost('Keep it', () => phone.keepOnMeeting(), { 'data-id': 'keep' }),
      ghost('Pick another time', () => ui.open('pick', clash.slot)),
    ),
  );
}

function moveCard(phone, ui, look) {
  const { move } = phone;
  const [before, after] = words.moved.change(move);
  return scene(
    { ...look, headline: words.moved.headline(move) },
    h('p', {}, h('s', {}, before), ' → ', h('strong', {}, after)),
    h('p', {}, words.moved.reason(move)),
    h('p.muted', {}, words.moved.keep(phone.plan.length)),
    pair(
      ghost('Undo', () => phone.undoMove(), { 'data-id': 'undo' }),
      ghost('Pick another time', () =>
        ui.open(
          'pick',
          phone.plan.find((item) => item.id === move.id),
        ),
      ),
    ),
  );
}

function rainCard(phone, look) {
  const { rain } = phone;
  const place = ({ name, away }) => h('li', {}, h('span', {}, name), h('span.muted', {}, `${away} away`));
  return scene(
    { ...look, headline: words.rain.headline(rain, phone.now) },
    h('p.muted', {}, words.rain.detail(rain)),
    rain.indoors && h('ul.places', { 'aria-label': 'Gyms nearby' }, rain.gyms.map(place)),
    rain.window && primary('Move', () => phone.moveForRain(), { 'data-id': 'move' }),
    pair(
      !rain.indoors && ghost('Indoors', () => phone.goIndoors(), { 'data-id': 'indoors' }),
      ghost('Keep', () => phone.keepInRain(), { 'data-id': 'keep' }),
    ),
  );
}

function suggestionCard(phone, ui, session, look) {
  const strength = phone.workout && dayStart(session.start) === TODAY;
  const buttons = ui.justAdded
    ? h(
        'div.answers',
        {},
        h('strong.added', {}, '✓ Added'),
        quiet('Undo', () => ui.undoAdd(), { 'data-id': 'undo' }),
      )
    : h(
        'div.answers',
        {},
        primary('Add to plan', () => ui.add(session), { 'data-id': 'add' }),
        quiet('Not now', () => phone.notNow(session), { 'data-id': 'not-now' }),
        quiet('Why', () => ui.open('why', session), { 'data-id': 'why' }),
      );
  return scene(
    { ...look, headline: words.suggestion.statement(session), size: 'hero' },
    h('p', {}, words.suggestion.detail(session)),
    strength && moves(phone.workout),
    phone
      .basis(session)
      .filter((basis) => !basis.said)
      .map(({ text }) => h('p.chip', {}, text)),
    buttons,
  );
}

function moves(workout) {
  const card = (item) => {
    const move = workout.library.get(item.movementId);
    return h(
      'li',
      {},
      h('img', { src: `movements/${move.images[0]}`, alt: '' }),
      h('strong', {}, move.name),
      h('span.muted', {}, `${item.sets} × ${workout.target(item)}`),
    );
  };
  return h(
    'div',
    {},
    h('p.muted', {}, `${workout.items.length} movements`),
    h('ul.moves', { tabindex: 0, 'aria-label': 'Movements in this workout' }, workout.items.map(card)),
  );
}

function nextCard(phone, ui, look) {
  const { next } = phone;
  if (!next) return scene({ ...look, headline: 'Nothing planned yet.', size: 'hero' });
  return scene(
    { ...look, headline: `${words.title(next)} ${words.when(next.start, phone.now)} at ${clock(next.start)}`, size: 'hero' },
    h('p', {}, `${words.minutes(next)} minutes.`),
    ghost('Pick another time', () => ui.open('pick', next)),
  );
}

function placementCard(phone, look) {
  const { proposed, question } = phone.placement;
  const [lead, ...others] = proposed;
  const badge = (block) => words.placementBadge(block) && h('span.badge', {}, words.placementBadge(block));
  if (question)
    return scene(
      { ...look, headline: question.text },
      question.answers.map((one) => ghost(one.label, () => phone.answerPlacement(one.id))),
      quiet('Not now', () => phone.dismiss()),
    );
  return scene(
    { ...look, headline: words.placementLine(lead) },
    h('p.with-badge', {}, h('span', {}, lead.reason), badge(lead)),
    others.map((block) => h('p.with-badge', {}, h('span', {}, words.placementLine(block)), badge(block))),
    pair(
      primary('Confirm', () => phone.confirmPlacement(), { 'data-id': 'confirm' }),
      ghost('Not now', () => phone.dismiss()),
    ),
    h('p.muted', {}, 'Not on your calendar until you confirm. Drag the dashed block to change its time.'),
  );
}

export const EVERYTHING_GOES =
  'Everything I worked out about your routine and your body is deleted, with your workout records (sets and weights), past plans and shoe record. This can’t be undone. Your workouts in Apple Health stay.';

function pendingCard(phone, look) {
  const { kind, title } = phone.pending;
  const keep = primary('Keep', () => phone.dismiss(), { class: 'primary keep', 'data-id': 'keep' });
  if (kind === 'which')
    return scene(
      { ...look, headline: 'Forget one day, or everything?' },
      h('p', {}, 'Nothing is forgotten yet. Choose, and I’ll ask once more before deleting anything.'),
      keep,
      phone.memory.days.slice(0, 1).map((day) => {
        const title = words.dayTitle(day);
        return quiet(title[0].toUpperCase() + title.slice(1), () => phone.askToForget({ kind: 'day', day, title }));
      }),
      quiet('Everything', () => phone.askToForget({ kind: 'everything' }), { class: 'quiet danger' }),
    );
  const [headline, detail] = {
    stop: [`Stop planning around ${title}?`, 'I won’t use it until you restore it in What I remember.'],
    day: [`Forget ${title}?`, `What I worked out from ${title} is deleted, and that day alone. It is left out from now on.`],
    everything: ['Forget everything I remember?', EVERYTHING_GOES],
  }[kind];
  const confirm = quiet(kind === 'stop' ? 'Stop' : 'Forget', () => phone.confirmPending(), { class: 'quiet danger', 'data-id': 'forget' });
  return scene({ ...look, headline }, h('p', {}, detail), h('div.answers', {}, keep, confirm));
}

// Under the hero

function notes(phone) {
  const note = (text, undo) =>
    h('div.note', { role: 'status' }, h('p.muted', {}, text), quiet('Undo', undo, { class: 'quiet small', 'data-id': 'undo-note' }));
  return [
    phone.declined && note(phone.declined.text, () => phone.undoNotNow()),
    phone.notUsed && note(phone.notUsed.text, () => phone.restore(phone.notUsed.key)),
  ];
}

function homeRow(phone) {
  if (!phone.workout) return null;
  if (phone.homeDone) return h('p.done', { role: 'status' }, 'Today’s home workout is done.');
  return h('p.at-home', {}, `Today at home: ${FOCUS[phone.workout.focus]}, about ${phone.workout.minutes} minutes.`);
}

function week(phone, ui) {
  const open = phone.suggestions;
  const planned = phone.plan.length;
  const line = planned || !phone.rules ? (planned ? words.weekLine(planned, phone.plan.filter((item) => item.end <= phone.now).length) : open.length ? 'Nothing planned yet. Start with the suggestion above.' : 'Your week is open.') : words.weekLine(phone.homeDays, phone.homeDone ? 1 : 0).replace('This week:', 'This week at home:'); // prettier-ignore
  return h(
    'section.week',
    {},
    h('h3', {}, line),
    phone.placement ? weekCalendar(phone) : picture(phone, ui),
    !phone.placement && open.length > 1 && quiet(`Add all ${open.length}`, () => phone.addAll(), { class: 'quiet strong end' }),
  );
}

function picture(phone, ui) {
  const days = Array.from({ length: 7 }, (_, ahead) => TODAY + ahead * DAY);
  const added = phone.plan.map((item) => ({ item, planned: true }));
  const blocks = [...added, ...phone.suggestions.map((item) => ({ item, planned: false }))];
  const counts = Map.groupBy(blocks, ({ item }) => timeWords(item.start));
  const [common, most] = [...counts].sort((a, b) => b[1].length - a[1].length)[0] ?? [null, []];
  const shared = most.length > 1 && common;
  const column = (day, ahead) => {
    const today = blocks.filter(({ item }) => dayStart(item.start) === day);
    const label = weekday(day);
    return h(
      `li${ahead ? '' : '.today'}`,
      {},
      h(
        'div.blocks',
        {},
        today.map(({ item, planned }) => block(item, planned, shared, () => ui.add(item, { quietly: true }))),
      ),
      phone.busy.length > 0 && busyStrip(phone.busy, day),
      h('span.letter', { 'aria-label': label }, label[0]),
    );
  };
  return [
    h('ol.days', {}, days.map(column)),
    h(
      'p.legend.muted',
      {},
      shared && h('span', {}, `${most.length === blocks.length ? 'All' : 'Most'} at ${common}`),
      phone.busy.length > 0 && h('span.busy-key', {}, 'Your calendar'),
    ),
  ];
}

/**
 * Makes a block's words as small as its column needs, as the app does: fonts differ in width between systems. It
 * measures after each step, because Linux rounds the width of every letter, so half the size is not half the width.
 */
const fitted = new ResizeObserver((entries) => {
  for (const { target } of entries) {
    const words = [...target.querySelectorAll('.word, small')];
    const room = target.getBoundingClientRect().width * 0.88;
    let size = 1;
    target.style.setProperty('--word', size);
    while (size > SMALLEST_WORD && Math.max(...words.map(textWidth)) > room) {
      size -= 0.04;
      target.style.setProperty('--word', size);
    }
  }
});
const SMALLEST_WORD = 0.4;

/** The width of the letters themselves: a button doesn't tell when centred words run out of it. */
function textWidth(element) {
  const text = document.createRange();
  text.selectNodeContents(element);
  return text.getBoundingClientRect().width;
}

function block(item, planned, shared, add) {
  const element = blockPicture(item, planned, shared, add);
  fitted.observe(element);
  return element;
}

function blockPicture(item, planned, shared, add) {
  const time = timeWords(item.start);
  const text = [h('span.word', {}, words.title(item)), time !== shared && h('small', {}, time)];
  if (!planned)
    return h(
      'button.block.open',
      { click: add, type: 'button', 'aria-label': `Add ${words.title(item)}, ${weekday(item.start)} at ${time}` },
      h('b', {}, '+'),
      text,
    );
  const sky = skyAt(item.start);
  return h(
    `div.block.sky-${sky}`,
    { role: 'img', 'aria-label': `${words.title(item)} at ${time}, on your plan` },
    h('div.small-sky', {}, skyPicture(sky, 46, 30)),
    h('div.hill', {}, text),
  );
}

function busyStrip(busy, day) {
  const strip = h('div.busy', { 'aria-hidden': 'true' });
  for (const { start, end } of busy.filter((one) => dayStart(one.start) === day)) {
    const [from, to] = [hourOf(start), hourOf(end)].map((hour) => Math.min(1, Math.max(0, (hour - STRIP[0]) / (STRIP[1] - STRIP[0]))));
    if (to <= from) continue;
    const bar = h('i');
    bar.style.top = `${from * 100}%`;
    bar.style.height = `calc(${(to - from) * 100}% - 1px)`;
    strip.append(bar);
  }
  return strip;
}

function plan(phone, ui) {
  const inHero =
    !phone.clash && !phone.rain && !phone.move && !phone.placement && !phone.ask && !phone.pending && !phone.top && !ui.justAdded;
  const rows = phone.plan.filter((item) => !inHero || item !== phone.next);
  const row = (item) =>
    h(
      'li',
      {},
      h(
        'button',
        { click: () => ui.open('pick', item), type: 'button' },
        h('span.day', {}, weekday(item.start), phone.move?.id === item.id && h('span.badge', {}, 'Moved')),
        h('span.time', {}, clock(item.start)),
        h('span.muted', {}, `${words.title(item)}, ${words.minutes(item)} minutes.`),
      ),
    );
  return rows.length > 0 && h('ul.plan', { 'aria-label': 'On your plan' }, rows.map(row));
}

function askBar(ui) {
  const field = h('input', {
    'data-id': 'ask',
    'aria-label': 'Ask Evergreen',
    placeholder: `${answers[0].sentence}…`,
    autocomplete: 'off',
    maxlength: 200,
    enterkeyhint: 'send',
    input: () => (ui.typed = field.value),
  });
  field.value = ui.typed;
  const submit = (event) => {
    event.preventDefault();
    if (field.value.trim()) ui.say(field.value.trim());
  };
  return h('form.ask', { submit }, field, h('button.send', { type: 'submit', 'aria-label': 'Send' }, '↑'));
}
