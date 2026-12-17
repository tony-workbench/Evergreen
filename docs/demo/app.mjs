// The page: the app on a phone, one thing to try at a time, and what happens in the person's day beside it.
import { answers } from './answers.mjs';
import { DayLine } from './parts/day-line.mjs';
import { h, still, wait } from './parts/dom.mjs';
import { Phone } from './parts/model.mjs';
import { pine } from './parts/pine.mjs';
import { sheet } from './parts/sheets.mjs';
import { today } from './parts/today.mjs';
import { answerTyped } from './parts/typed.mjs';
import { workoutPage } from './parts/workout-page.mjs';

/** Seconds from the start until the meeting lands and until its free time shows, and what an answer takes. */
const LANDS = 1;
const FREE = 1.1;
const THINKS = 1.3;
const ADDED = 4;

const STEPS = [
  {
    name: 'meeting',
    seed: 'meeting',
    title: 'Your day changes. Your run still fits.',
    next: 'What if it rains?',
    line: { from: 6, to: 11 },
  },
  { name: 'rain', seed: 'rain', title: 'It looks for the dry hours.', next: 'Ask for a change', line: { from: 6, to: 15, rain: true } },
  { name: 'ask', seed: 'ask', title: 'Say it in a sentence.', next: 'Ask it why' },
  { name: 'why', seed: 'week', title: 'It has a reason. You can say no.', next: 'What it remembers' },
  { name: 'memory', seed: 'week', title: 'It learns your routine. You can make it forget.', next: 'Train at home', opens: 'memory' },
  { name: 'home', seed: 'home', title: 'At home, it takes you through the workout.', next: null },
];

const screen = document.querySelector('#screen');
const beside = document.querySelector('#beside');
const heading = document.querySelector('#title');
const steps = document.querySelector('#steps');

let step = 0;
let line = null;
let followed = null;
let offersFree = false;
/** Goes up with every new start, so that what was still waiting for the one before is dropped. */
let run = 0;

const ui = {
  sheet: null,
  typed: '',
  justAdded: null,
  mood: 'greeting',
  swapping: false,
  restUntil: null,
  ticking: undefined,
  draw: () => draw(),
  open(name, about) {
    ui.sheet = { name, about };
    draw();
  },
  /** Closes the sheet; `change` is what its button does, and `then` another sheet to open. */
  close(change, then) {
    clearInterval(ui.ticking);
    Object.assign(ui, { sheet: then ? { name: then } : null, mood: 'standing', swapping: false, restUntil: null });
    if (change) change();
    else draw();
  },
  async add(session, { quietly = false } = {}) {
    if (!quietly) ui.justAdded = session;
    ui.mood = 'cheering';
    phone.add(session);
    ui.mood = 'standing';
    if (quietly) return;
    const mine = run;
    await wait(ADDED);
    if (mine !== run || ui.justAdded !== session) return;
    ui.justAdded = null;
    draw();
  },
  undoAdd() {
    const { id } = ui.justAdded;
    ui.justAdded = null;
    phone.takeOff(id);
  },
  /** A typed sentence, read as the app reads it when its AI can't be reached. */
  say: (sentence) => reply(() => answerTyped(sentence, phone), 'Read by word matching, without the AI.'),
  cancel() {
    run += 1;
    phone.dismiss();
  },
};
const phone = new Phone(() => draw());

async function reply(answer, how) {
  run += 1;
  const mine = run;
  ui.typed = '';
  ui.justAdded = null;
  phone.working();
  await wait(still() ? 0 : THINKS);
  if (mine !== run) return;
  answer();
  const note = beside.querySelector('.how');
  if (note) note.textContent = how;
}

/** An example: a fresh start, then what the model really answered to that sentence (answers.mjs). */
async function example({ sentence, agent, intent, text }) {
  start();
  const mine = run;
  ui.typed = sentence;
  draw();
  await wait(still() ? 0 : 0.6);
  if (mine !== run) return;
  await reply(() => (intent ? phone.askCalendar(intent) : phone.answer(agent === 'memory' ? 'Memory' : 'Plan', text)), 'Answered by Claude Sonnet 5.6, recorded with the app’s own prompts.'); // prettier-ignore
}

function draw() {
  const focused = screen.contains(document.activeElement) ? document.activeElement.dataset.id : null;
  const scrolled = new Map([...screen.querySelectorAll('.page, .sheet-page')].map((page) => [page.dataset.id, page.scrollTop]));
  const heroBefore = screen.querySelector('.scene h2')?.textContent;

  const under = h('div.home', { inert: Boolean(ui.sheet) }, today(phone, ui));
  const over = ui.sheet && (ui.sheet.name === 'workout' ? workoutPage(phone, ui) : sheet(phone, ui));
  screen.replaceChildren(under, ...(over ? [h('div.shade', { click: () => ui.close() }), over] : []));
  ui.mood = ui.mood === 'done' ? 'done' : 'standing';

  const heroChanged = screen.querySelector('.scene h2')?.textContent !== heroBefore;
  for (const page of screen.querySelectorAll('.page, .sheet-page'))
    page.scrollTop = page.dataset.id === 'today' && heroChanged ? 0 : (scrolled.get(page.dataset.id) ?? 0);
  if (focused !== null) {
    const inside = over ?? under;
    (inside.querySelector(`[data-id="${CSS.escape(focused ?? '')}"]`) ?? inside.querySelector('[data-id="headline"]'))?.focus({
      preventScroll: true,
    });
  }
  line?.draw(phone, followed, offersFree);
}

/** Starts the step on screen over. */
function start() {
  run += 1;
  clearInterval(ui.ticking);
  const { seed, opens } = STEPS[step];
  Object.assign(ui, {
    sheet: opens ? { name: opens } : null,
    typed: '',
    justAdded: null,
    mood: 'greeting',
    swapping: false,
    restUntil: null,
  });
  offersFree = false;
  phone.seed(seed);
}

/** The meeting lands by itself, once; everything after that is the visitor's. */
async function playMeeting() {
  const mine = run;
  if (!still()) await wait(LANDS);
  if (mine !== run) return;
  phone.landMeeting();
  if (!still()) await wait(FREE);
  if (mine !== run) return;
  offersFree = true;
  draw();
}

function show(index) {
  step = index;
  const { title, line: hours, seed } = STEPS[step];
  document.body.dataset.step = seed;
  heading.textContent = title;
  line = hours ? new DayLine(hours) : null;
  beside.replaceChildren(...(line ? [line.element] : seed === 'ask' ? examples() : []));
  steps.replaceChildren(...controls());
  start();
  if (line) {
    followed = phone.plan[0].id;
    draw();
  }
  if (seed === 'meeting') playMeeting();
}

const examples = () => [
  h('p.label', { id: 'try' }, 'Try an example'),
  h(
    'div.examples',
    { role: 'group', 'aria-labelledby': 'try' },
    answers.map((one) => h('button', { click: () => example(one), type: 'button' }, one.sentence)),
  ),
  h('p.how', { role: 'status' }, 'Or type your own: this page reads it by word matching, as the app does when its AI can’t be reached.'),
];

function controls() {
  const go = (index) => () => {
    if (index !== step) history.pushState(null, '', `#${STEPS[index].name}`);
    show(index);
    heading.focus();
  };
  const { next, seed } = STEPS[step];
  return [
    h(
      'p.where',
      { role: 'img', 'aria-label': `Step ${step + 1} of ${STEPS.length}` },
      STEPS.map((_, index) => h(`i${index <= step ? '.reached' : ''}`)),
    ),
    h('button.back', { click: go(step - 1), type: 'button', hidden: step === 0 }, 'Back'),
    h('button.again', { click: go(step), type: 'button' }, seed === 'meeting' ? 'Play again' : 'Start over'),
    next
      ? h('button.next', { click: go(step + 1), type: 'button' }, next, h('span', { 'aria-hidden': 'true' }, '→'))
      : h('a.next', { href: 'https://github.com/tony-workbench/Evergreen' }, 'Get the app’s code'),
  ];
}

document.querySelector('#mark').append(pine('standing'));
document.addEventListener('keydown', (event) => {
  if (event.key === 'Escape' && ui.sheet) ui.close();
});
/** The step the address names, so that a reload and the browser's Back keep it; the first one without a name. */
const named = () =>
  Math.max(
    0,
    STEPS.findIndex(({ name }) => name === location.hash.slice(1)),
  );
addEventListener('popstate', () => show(named()));
/** The phone is drawn at its real size and made smaller to fit the window. */
const fit = () => {
  const frame = document.querySelector('#phone');
  frame.style.setProperty('--fit', String(Math.min(1, (innerHeight - 48) / 868)));
};
addEventListener('resize', fit);
fit();
show(named());
document.body.classList.add('ready');
