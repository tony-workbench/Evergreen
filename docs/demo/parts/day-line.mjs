// One morning or day of the made-up person's calendar as a line, beside the phone: what lands on the run, and where it goes.
import { HOUR, bareHour, dayStart, hourOf, hourWords, weekday } from './clock.mjs';
import { h } from './dom.mjs';
import { rainChance } from './seeds.mjs';
import { title } from './words.mjs';

/** The line; its blocks slide when the plan changes. */
export class DayLine {
  /** @param {{from: number, to: number, rain?: boolean}} options - The hours it shows, and whether the rain is drawn. */
  constructor({ from, to, rain = false }) {
    Object.assign(this, { from, to, blocks: new Map() });
    this.track = h('div.track');
    this.name = h('p.line-day');
    const hours = Array.from({ length: to - from + 1 }, (_, index) => from + index).filter(
      (hour) => (hour - from) % (to - from > 6 ? 3 : 1) === 0,
    );
    const marks = hours.map((hour) => {
      const mark = h('span', {}, hour === from || hour === 12 ? hourWords(hour * HOUR) : bareHour(hour * HOUR));
      mark.style.left = `${this.#at(hour)}%`;
      return mark;
    });
    if (rain) this.track.append(this.#rain());
    this.element = h(
      `div.day-line${rain ? '.with-rain' : ''}`,
      { 'aria-hidden': 'true' },
      this.name,
      this.track,
      h('div.marks', {}, marks),
    );
  }

  #at = (hour) => ((hour - this.from) / (this.to - this.from)) * 100;

  #rain() {
    const bars = Array.from({ length: this.to - this.from }, (_, index) => {
      const bar = h('i');
      bar.style.height = `${rainChance(this.from + index)}%`;
      return bar;
    });
    return h('div.rain-bars', {}, bars);
  }

  /**
   * Draws the day of the workout `id`.
   *
   * @param {import('./model.mjs').Phone} phone - The app's state.
   * @param {string} id - The workout the line follows.
   * @param {boolean} offersFree - Whether the free time is shown already.
   */
  draw(phone, id, offersFree) {
    const run = phone.plan.find((item) => item.id === id);
    if (!run) return;
    this.name.textContent = weekday(run.start);
    const day = dayStart(run.start);
    const shown = [{ key: 'run', kind: 'run', label: title(run), ...pick(run) }];
    phone.busy.forEach((one, index) => {
      if (dayStart(one.start) === day) shown.push({ key: `busy-${index}`, kind: 'meeting', label: 'Meeting', ...pick(one) });
    });
    if (phone.clash?.proposed && offersFree) shown.push({ key: 'free', kind: 'free', label: 'Free', ...pick(phone.clash.proposed) });
    for (const [key, element] of this.blocks) {
      if (shown.some((one) => one.key === key)) continue;
      element.remove();
      this.blocks.delete(key);
    }
    for (const one of shown) this.#place(one);
  }

  #place({ key, kind, label, start, end }) {
    const [from, to] = [hourOf(start), hourOf(end)];
    if (to <= this.from || from >= this.to) return;
    let element = this.blocks.get(key);
    if (!element) {
      element = h(`div.piece.is-${kind}`, {}, h('span', {}, label));
      this.blocks.set(key, element);
      this.track.append(element);
    }
    Object.assign(element.style, { left: `${this.#at(from)}%`, width: `${this.#at(to) - this.#at(from)}%` });
  }
}

const pick = ({ start, end }) => ({ start, end });
