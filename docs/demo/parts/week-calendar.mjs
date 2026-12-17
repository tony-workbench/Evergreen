// The week hour by hour while a proposed time waits: its dashed block can be dragged, or moved with the arrow keys
// (app/Evergreen/Views/Today/WeekCalendar.swift).
import { DAY, HOUR, MINUTE, TODAY, bareHour, dayStart, hourOf, hourWords, span, weekday } from './clock.mjs';
import { h } from './dom.mjs';
import { title } from './words.mjs';

const TALLEST = 300;
const HOUR_HEIGHT = 44;
const LEAST_HOURS = 6;
const SHORTEST_BLOCK = 20;
const SNAP = 15 * MINUTE;
/** The share of the width the proposed day takes, and the room for the hours at the left. */
const FOCUS = 0.6;
const GUTTER = 13;

/** @param {import('./model.mjs').Phone} phone - The app's state, with a placement waiting. @returns {HTMLElement} */
export function weekCalendar(phone) {
  const proposed = phone.placement.proposed.filter((block) => block.status !== 'cancelled');
  const replaced = new Set(proposed.flatMap((block) => [block.id, block.sessionId]));
  const planned = phone.plan.map((item) => ({ ...item, kind: replaced.has(item.id) ? 'ghost' : 'workout', title: title(item) }));
  const shown = [...planned, ...proposed.map((block) => ({ ...block, kind: 'proposed' }))];
  const [from, to] = hoursFor(shown);
  const tall = Math.min(HOUR_HEIGHT, TALLEST / (to - from));
  const focus = proposed.length ? (dayStart(proposed[0].start) - TODAY) / DAY : 0;
  const columns = columnsFor(focus);

  const grid = h('div.grid', {});
  grid.style.height = `${(to - from) * tall}px`;
  const place = (element, { start, end }, least) => {
    const column = columns[(dayStart(start) - TODAY) / DAY];
    if (!column || hourOf(start) >= to || hourOf(end) <= from) return;
    const top = Math.max(0, hourOf(start) - from) * tall;
    const height = Math.max(least, ((end - start) / HOUR) * tall);
    Object.assign(element.style, { left: `${column.x}%`, width: `calc(${column.width}% - 4px)`, top: `${top}px`, height: `${height}px` });
    grid.append(element);
  };
  const today = h('div.today');
  Object.assign(today.style, { left: `${columns[0].x}%`, width: `${columns[0].width}%` });
  grid.append(today);
  for (let hour = from; hour < to; hour += 1) {
    const line = h(
      'div.hour',
      { 'aria-hidden': 'true' },
      (hour - from) % (tall < 30 ? 2 : 1) === 0 && h('span', {}, hourWords(hour * HOUR)),
    );
    line.style.top = `${(hour - from) * tall}px`;
    grid.append(line);
  }
  for (const one of phone.busy) place(h('div.slot.is-busy'), one, 0);
  for (const one of shown) {
    const roomy = one.kind !== 'workout';
    const wide = (dayStart(one.start) - TODAY) / DAY === focus;
    const words = wide && `${one.title} ${roomy ? span(one.start, one.end) : bareHour(one.start)}`;
    const block = h(one.kind === 'proposed' ? 'button.slot.is-proposed' : `div.slot.is-${one.kind}`, {}, words);
    if (one.kind === 'proposed') {
      block.type = 'button';
      block.dataset.id = 'proposed';
      block.setAttribute(
        'aria-label',
        `Proposed: ${one.title}, ${weekday(one.start)} ${span(one.start, one.end)}. Up and down arrows change the time.`,
      );
      makeDraggable(block, tall, (steps) => phone.dragPlacement(one.id, one.start + steps * SNAP));
    }
    place(block, one, SHORTEST_BLOCK);
  }
  const letters = h('div.letters', { 'aria-hidden': 'true' });
  columns.forEach((column, index) => {
    const name = weekday(TODAY + index * DAY);
    const letter = h(`span${index ? '' : '.now'}`, {}, index === focus ? name : name[0]);
    Object.assign(letter.style, { left: `${column.x}%`, width: `${column.width}%` });
    letters.append(letter);
  });
  return h('div.week-calendar', {}, letters, grid);
}

/** From an hour before the first workout to an hour after the last, six hours at least. */
function hoursFor(shown) {
  const first = Math.floor(Math.min(...shown.map((one) => hourOf(one.start))));
  const last = Math.ceil(Math.max(...shown.map((one) => hourOf(one.end))));
  const from = Math.max(0, first - 1);
  const to = Math.min(24, Math.max(last + 1, from + LEAST_HOURS));
  return [Math.max(0, Math.min(from, to - LEAST_HOURS)), to];
}

function columnsFor(focus) {
  const room = 100 - GUTTER;
  let x = GUTTER;
  return Array.from({ length: 7 }, (_, index) => {
    const column = { x, width: index === focus ? room * FOCUS : (room * (1 - FOCUS)) / 6 };
    x += column.width;
    return column;
  });
}

function makeDraggable(block, tall, moveBy) {
  let from = null;
  const offset = (event) => event.clientY - from;
  // The phone may be drawn smaller than it is, so a drag is measured on the screen and brought back to its own size.
  const scale = () => block.getBoundingClientRect().height / block.offsetHeight || 1;
  block.addEventListener('pointerdown', (event) => {
    from = event.clientY;
    block.setPointerCapture(event.pointerId);
  });
  block.addEventListener('pointermove', (event) => {
    if (from !== null) block.style.transform = `translateY(${offset(event) / scale()}px)`;
  });
  block.addEventListener('pointerup', (event) => {
    if (from === null) return;
    const steps = Math.round(((offset(event) / scale() / tall) * HOUR) / SNAP);
    from = null;
    block.style.transform = '';
    if (steps) moveBy(steps);
  });
  block.addEventListener('pointercancel', () => {
    from = null;
    block.style.transform = '';
  });
  block.addEventListener('keydown', (event) => {
    const step = { ArrowUp: -1, ArrowDown: 1 }[event.key];
    if (!step) return;
    event.preventDefault();
    moveBy(step);
  });
}
