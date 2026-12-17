// The workout page: one movement a screen, the rest between sets, and how it went (app/Evergreen/Views/Workout).
import { NOW } from './clock.mjs';
import { h } from './dom.mjs';
import { pine } from './pine.mjs';
import { skyAt, skyPicture } from './sky.mjs';
import { ghost, primary, quiet } from './today.mjs';
import { REST_STEP } from './workout.mjs';

const SECOND = 1000;
/** What each answer about soreness says back (`SorenessAnswer`). */
const SORENESS = [
  ['0–3', null],
  ['4', 'Next time has one set fewer.'],
  ['5 or more', 'That’s a lot. Rest today. If it’s sharp, or still there in a couple of days, ask a doctor or physio.'],
];

/**
 * The page over Today.
 *
 * @param {import('./model.mjs').Phone} phone - What the app holds.
 * @param {any} ui - `close()`, and `draw()` for what only this page changes.
 * @returns {HTMLElement} A dialog that fills the phone.
 */
export function workoutPage(phone, ui) {
  const { workout } = phone;
  const [content, bar] = ui.swapping ? swapList(workout, ui) : { move: movement, rest, finish }[workout.stage](workout, ui, phone);
  return h(
    'div.sheet.cover',
    { role: 'dialog', 'aria-modal': 'true', 'aria-label': 'Today’s workout' },
    h('header', {}, h('button.round', { click: () => ui.close(), type: 'button', 'data-id': 'close' }, 'Close')),
    h('div.sheet-page', {}, content),
    bar && h('div.pinned', {}, bar),
  );
}

/** Runs a change of the workout, then draws the page from its top. */
const does = (ui, change) => () => {
  change();
  ui.draw();
};

function movement(workout, ui) {
  const { move, item, index } = workout;
  const bar = (_, at) => h(`i${at <= index ? '.reached' : ''}`);
  const line = (title, text) => h('div', {}, h('h4', {}, title), h('p', {}, text));
  const { down, hold, up } = move.tempo ?? {};
  const content = [
    h('div.bars', { role: 'img', 'aria-label': `Movement ${index + 1} of ${workout.items.length}` }, workout.items.map(bar)),
    move.images &&
      h('img.picture', {
        src: `movements/${move.images[0]}`,
        alt: `${move.name}: the start position, then the end position, with the working muscles in green`,
      }),
    h(
      'div',
      {},
      h('h2.hero', { 'data-id': 'headline', tabindex: -1 }, move.name),
      h('p.target', {}, `Set ${workout.done[index] + 1} of ${item.sets}, ${workout.target(item)}`),
    ),
    workout.note && h('p.muted', { role: 'status' }, workout.note),
    h('p', {}, move.setup),
    h(
      'ol.steps',
      {},
      move.steps.map((step) => h('li', {}, step)),
    ),
    down && h('p', {}, `Down in ${down} seconds, hold ${hold}, up in ${up}.`),
    line('Where you should feel it', move.feel),
    line('It counts when', move.pass),
    line('Watch for', move.mistakes.join(' ')),
    count(workout, ui),
    h(
      'div.quiet-row',
      {},
      quiet(
        'Too hard',
        does(ui, () => workout.tooHard()),
      ),
      quiet(
        'Swap',
        does(ui, () => (ui.swapping = true)),
      ),
      quiet(
        'Skip',
        does(ui, () => workout.advance()),
      ),
    ),
  ];
  return [
    content,
    primary(
      'Done with this set',
      does(ui, () => workout.setDone()),
      { class: 'primary tall', 'data-id': 'set-done' },
    ),
  ];
}

function count(workout, ui) {
  const step = (label, by) =>
    h(
      'button',
      { click: does(ui, () => (workout.count = Math.max(0, workout.count + by))), type: 'button', 'aria-label': label, 'data-id': label },
      by > 0 ? '+' : '−',
    );
  return h(
    'div.count',
    {},
    h('p', {}, `${workout.item.reps ? 'Reps' : 'Seconds'} done: ${workout.count}`),
    h('div', {}, step('One less', -1), step('One more', 1)),
  );
}

function swapList(workout, ui) {
  const back = does(ui, () => (ui.swapping = false));
  const pick = (move) =>
    does(ui, () => {
      ui.swapping = false;
      workout.swap(move);
    });
  const { choices } = workout;
  const content = [
    h('h2.hero', { 'data-id': 'headline', tabindex: -1 }, 'Swap for'),
    choices.length
      ? choices.map((move) => ghost(move.name, pick(move)))
      : h('p', {}, 'There’s no easier or harder one next to this movement with what you have.'),
    quiet('Keep this one', back),
  ];
  return [content];
}

function rest(workout, ui) {
  const { index, item, done } = workout;
  ui.restUntil ??= Date.now() + item.rest * SECOND;
  const left = () => Math.max(0, Math.ceil((ui.restUntil - Date.now()) / SECOND));
  const shown = () => `${Math.floor(left() / 60)}:${String(left() % 60).padStart(2, '0')}`;
  const over = () => {
    clearInterval(ui.ticking);
    ui.restUntil = null;
    workout.stage = 'move';
    ui.draw();
  };
  const number = h('p.countdown', { role: 'timer', 'aria-label': 'Rest left' }, shown());
  clearInterval(ui.ticking);
  ui.ticking = setInterval(() => {
    number.textContent = shown();
    if (!left()) over();
  }, SECOND / 4);
  const change = (seconds) => () => {
    ui.restUntil += seconds * SECOND;
    number.textContent = shown();
  };
  return [
    h(
      'div.rest-page',
      {},
      h('h2.muted', { 'data-id': 'headline', tabindex: -1 }, 'Rest'),
      number,
      h('p.muted', {}, `Next: ${workout.move.name}, set ${done[index] + 1} of ${item.sets}.`),
      h('div.quiet-row', {}, quiet(`−${REST_STEP} s`, change(-REST_STEP)), quiet(`+${REST_STEP} s`, change(REST_STEP))),
      ghost('Skip rest', over, { 'data-id': 'skip-rest' }),
    ),
  ];
}

function finish(workout, ui, phone) {
  const sky = skyAt(NOW);
  const options = (name, labels) =>
    h('div.segments', { role: 'group', 'aria-label': name }, labels.map((label, index) => h('button', { click: () => choose(name, index), type: 'button', 'aria-pressed': String(workout.answers[name] === index), 'data-id': `${name}-${index}` }, label))); // prettier-ignore
  const choose = (name, index) => {
    workout.answers[name] = index;
    ui.draw();
  };
  const sore = workout.answers.Soreness;
  const content = [
    h(
      `section.scene.sky-${sky}`,
      {},
      h(
        'div.stage',
        {},
        h('h2.hero', { 'data-id': 'headline', tabindex: -1 }, 'That’s the workout.'),
        skyPicture(sky, 390, 190),
        h('div.buddy', {}, pine(ui.mood === 'done' ? 'standing' : 'cheering')),
      ),
    ),
    h('h3', {}, 'How sore is it now, 0 to 10?'),
    options(
      'Soreness',
      SORENESS.map(([label]) => label),
    ),
    SORENESS[sore]?.[1] && h('p.muted', { role: 'status' }, SORENESS[sore][1]),
    h('h3', {}, 'How was it?'),
    options('How it went', ['Too easy', 'About right', 'Too hard']),
  ];
  ui.mood = 'done';
  const done = () =>
    ui.close(() => {
      workout.restart();
      phone.finishHome();
    });
  return [content, primary('Finish', done, { class: 'primary tall', 'data-id': 'finish' })];
}
