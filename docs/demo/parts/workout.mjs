// The home workout: what the engine puts in today's session, and what each button on the workout page does to it
// (app/Evergreen/Model/AppModel+WorkoutPage.swift).
import { NOW, isoDay } from './clock.mjs';
import { call } from './engines.mjs';

export const REST_STEP = 15;

/** Today's session at home. */
export class Workout {
  /** @param {object} rules - The person's rules, as in seeds.mjs. */
  constructor(rules) {
    this.rules = structuredClone(rules);
    this.library = new Map(call('movementLibrary').movements.map((move) => [move.id, move]));
    const today = isoDay(NOW);
    const context = { now: `${today}T10:00:00-08:00`, history: { workouts: [], daily: [] }, memory: { rows: [] }, calendar: [], rules };
    const { homeWeek } = call('planContext', context);
    this.focus = homeWeek.days.find((one) => one.day === today).focus;
    this.minutes = rules.sessionMinutes.max;
    const { content } = call('workoutContent', {
      ...this.#shared(),
      sessionId: `home-${today}`,
      focus: this.focus,
      minutes: this.minutes,
      turn: 0,
    });
    this.items = content.items;
    this.restart();
  }

  restart() {
    this.index = 0;
    this.done = this.items.map(() => 0);
    this.note = null;
    this.stage = 'move';
    this.answers = {};
    this.count = this.low;
  }

  get item() {
    return this.items[this.index];
  }

  get move() {
    return this.library.get(this.item.movementId);
  }

  get low() {
    return (this.item.reps ?? this.item.seconds)[0];
  }

  /** "10–15 reps", "20–40 seconds each side". */
  target(item) {
    const [low, high] = item.reps ?? item.seconds;
    return `${low}–${high} ${item.reps ? 'reps' : 'seconds'}${this.library.get(item.movementId).sides === 2 ? ' each side' : ''}`;
  }

  /** "Done with this set": rest, or the next movement after the last set. */
  setDone() {
    this.done[this.index] += 1;
    this.note = null;
    if (this.done[this.index] >= this.item.sets) return this.advance();
    this.count = this.low;
    this.stage = 'rest';
    return undefined;
  }

  advance() {
    this.note = null;
    if (this.index + 1 >= this.items.length) {
      this.stage = 'finish';
      return;
    }
    this.index += 1;
    this.count = this.low;
    this.stage = 'move';
  }

  /** The easier and the harder movement next to this one that the rules leave open. */
  get choices() {
    return [this.#easier(this.move), this.library.get(this.move.harder)].filter((move) => move && this.#isOpen(move.id));
  }

  tooHard() {
    const move = this.move;
    const easier = this.#easier(move);
    if (!easier) {
      this.note = 'There’s nothing easier for this one. Do what you can; the next session goes lighter.';
      return;
    }
    this.rules.avoid.push(move.id);
    this.swap(easier);
    this.note = `Swapped to ${easier.name}. ${move.name} is left out from now on; you can bring it back in My rules.`;
  }

  /** Puts another movement in this one's place, for the sets left; the sets already done stay with the first. */
  swap(move) {
    const done = this.done[this.index];
    const next = {
      movementId: move.id,
      sets: Math.max(1, this.item.sets - done),
      reps: move.dose.reps,
      seconds: move.dose.seconds,
      rest: move.rest,
    };
    if (done) {
      this.item.sets = done;
      this.items.splice(this.index + 1, 0, next);
      this.done.splice(this.index + 1, 0, 0);
      this.index += 1;
    } else this.items[this.index] = next;
    this.note = null;
    this.count = this.low;
  }

  #easier(move) {
    let next = this.library.get(move.easier);
    while (next && !this.#isOpen(next.id)) next = this.library.get(next.easier);
    return next;
  }

  /** Whether the engine's own content check lets the person have it. */
  #isOpen(movementId) {
    const closed = ['unknown_movement', 'equipment_not_owned', 'avoided_movement', 'gated_movement'];
    const { violations } = call('checkContent', { ...this.#shared(), content: { items: [{ movementId, sets: 1 }] } });
    return !violations.some((one) => closed.includes(one.code));
  }

  #shared() {
    return { rules: this.rules, history: [], loads: {} };
  }
}
