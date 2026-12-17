// What opens over Today: "Why this", "What I remember", and the choices of "Pick another time" and "Forget everything".
import { WEEKDAYS, clock, weekday } from './clock.mjs';
import { h } from './dom.mjs';
import { EVERYTHING_GOES, ghost, quiet } from './today.mjs';
import { dayTitle, noun, suggestion, when } from './words.mjs';

/**
 * The open sheet.
 *
 * @param {import('./model.mjs').Phone} phone - What the app holds.
 * @param {any} ui - What is open, with `close()`.
 * @returns {HTMLElement} A dialog inside the phone.
 */
export function sheet(phone, ui) {
  const { name, about } = ui.sheet;
  if (name === 'why') return panel(ui, 'Why this', 'half', why(phone, ui, about));
  if (name === 'memory') return panel(ui, 'What I remember', 'full', memory(phone, ui));
  if (name === 'pick') return choices(ui, `Move ${weekday(about.start)}’s ${noun(about)}`, null, pickTimes(phone, ui, about));
  if (about)
    return askFirst(
      ui,
      `Forget ${dayTitle(about)}?`,
      'The day is left out of everything I work out from then on. This can’t be undone.',
      () => phone.forgetDay(about),
    );
  return askFirst(ui, 'Forget everything?', `${EVERYTHING_GOES} I write nothing new until you turn it back on.`, () =>
    phone.forgetEverything(),
  );
}

/** Asked before anything is forgotten; both answers go back to "What I remember". */
const askFirst = (ui, question, detail, forgets) =>
  choices(ui, question, detail, [
    ghost('Forget', () => ui.close(forgets, 'memory'), { class: 'ghost danger', 'data-id': 'forget-now' }),
    ghost('Keep', () => ui.open('memory')),
  ]);

const capital = (text) => text[0].toUpperCase() + text.slice(1);

const panel = (ui, title, size, content) =>
  h(
    `div.sheet.${size}`,
    { role: 'dialog', 'aria-modal': 'true', 'aria-label': title },
    h('header', {}, h('h2', {}, title), h('button.round', { click: () => ui.close(), type: 'button', 'data-id': 'headline' }, 'Done')),
    h('div.sheet-page', { 'data-id': `sheet-${title}` }, content),
  );

const choices = (ui, title, detail, buttons) =>
  h(
    'div.sheet.choices',
    { role: 'alertdialog', 'aria-modal': 'true', 'aria-label': title },
    h('h2', { 'data-id': 'headline', tabindex: -1 }, title),
    detail && h('p.muted', {}, detail),
    buttons,
  );

function pickTimes(phone, ui, slot) {
  const label = (start) => {
    return `${capital(when(start, phone.now))} ${clock(start)}`;
  };
  const times = phone.otherTimes(slot).map((start) => ghost(label(start), () => ui.close(() => phone.moveTo(slot, start))));
  return [...times, quiet('Cancel', () => ui.close(), { class: 'quiet center' })];
}

function why(phone, ui, session) {
  const basis = ({ key, text, detail }) =>
    h(
      'li',
      {},
      h('p.source', {}, h('span', { 'aria-hidden': 'true' }, key ? '♡ ' : '▤ '), key ? 'Apple Health' : 'Calendar'),
      h('p.strong', {}, text),
      h('p.muted', {}, detail),
      key && quiet('Not true for me', () => ui.close(() => phone.notTrue(key)), { class: 'quiet small', 'data-id': 'not-true' }),
    );
  const bases = phone.basis(session);
  return [
    h('h3.question', {}, `${suggestion.statement(session)} ${suggestion.detail(session)}`),
    bases.length
      ? h('ul.bases', {}, bases.map(basis))
      : h('p.muted', {}, 'This one comes from a general rule, not from anything I’ve learned about you yet.'),
  ];
}

function memory(phone, ui) {
  const { routine, figures } = phone.memory.shown;
  const empty = phone.memory.forgotten ? 'I’m not remembering this.' : null;
  return [
    h(
      'section',
      {},
      h('h3', {}, 'Your routine'),
      !routine.patterns.length &&
        !routine.sentences.length &&
        h('p.line.muted', {}, empty ?? 'Nothing here. I learn this from your workouts.'),
      routine.patterns.map((pattern) => patternRow(phone, pattern)),
      routine.sentences.map(({ keys, text }) =>
        h(
          'div.line',
          {},
          h('p', {}, text),
          quiet('Stop', () => keys.forEach((key) => phone.stop(key)), { class: 'quiet small', 'aria-label': `Stop using this: ${text}` }),
        ),
      ),
    ),
    h(
      'section',
      {},
      h('h3', {}, 'Your body'),
      !figures.length && h('p.line.muted', {}, empty ?? 'Nothing here. I need a few nights of sleep and resting heart rate.'),
      figures.length > 0 &&
        h(
          'dl.figures',
          {},
          figures.map(({ value, caption }) => h('div', {}, h('dt', {}, caption), h('dd', {}, value))),
        ),
    ),
    phone.memory.stopped.length > 0 && stopped(phone),
    h('section.forget', {}, forget(phone, ui)),
  ];
}

function patternRow(phone, { sentence, days }) {
  const dot = (name, day) =>
    days[day]
      ? h(
          'button.on',
          { click: () => phone.stop(days[day]), type: 'button', 'aria-label': `${name}. Stop using this day`, 'data-id': `day-${day}` },
          h('span', {}, name[0]),
        )
      : h('span.off', { 'aria-hidden': 'true' }, h('span', {}, name[0]));
  return h(
    'div.pattern',
    {},
    h('p', {}, sentence),
    h('div.dots', {}, WEEKDAYS.map(dot)),
    h('p.muted', {}, 'Tap a day to stop planning around it.'),
  );
}

const stopped = (phone) =>
  h(
    'section',
    {},
    h('h3.muted', {}, 'Stopped'),
    phone.memory.stoppedLines.map(({ key, text }) =>
      h(
        'div.line',
        {},
        h('s.muted', {}, text),
        quiet('Restore', () => phone.restore(key), { 'aria-label': `Restore ${text}`, 'data-id': `restore-${key}` }),
      ),
    ),
  );

function forget(phone, ui) {
  if (phone.memory.forgotten)
    return h(
      'div.line',
      {},
      h('p', {}, 'Everything is forgotten and stays off.'),
      quiet('Remember again', () => phone.rememberAgain(), { 'data-id': 'remember' }),
    );
  const days = phone.memory.days;
  const picker = h(
    'select',
    { 'aria-label': 'Day to forget' },
    days.map((day) => h('option', { value: day }, capital(dayTitle(day)))),
  );
  return [
    days.length > 0 &&
      h(
        'div.line',
        {},
        quiet('Forget a day', () => ui.open('forget', picker.value), { 'data-id': 'forget-a-day' }),
        picker,
      ),
    h(
      'div.line',
      {},
      quiet('Forget everything', () => ui.open('forget'), { 'data-id': 'forget-everything' }),
    ),
  ];
}
