// What goes into a home session: which movements, how many sets and reps, how heavy the backpack is. Code builds it from the
// movement library (data/movements.json), the person's rules and what they did last time, and code checks anything a model
// proposes against the same library. A model may only name movements and numbers; every word the person reads about a
// movement comes from the library, so the same movement reads the same on every day.
// How a movement moves on (more reps, slower, heavier, harder) is in content/progress.mjs.
import library from '../data/movements.json' with { type: 'json' };
import { MOVEMENTS } from './content/library.mjs';

/** @import { Movement } from './types.mjs' */

export { MOVEMENTS, movementOf, MAIN_PATTERNS, chainOf, PATTERN_WORDS } from './content/library.mjs';
export { LOAD_MAX_KG, mastered, slowStepDone, nextIsSlow, blockOf, patternUsable, pickInChain } from './content/progress.mjs';
export {
  MAX_NEW,
  SETUP_SECONDS,
  LOAD_STEP_KG,
  SLOW_EXTRA_SECONDS,
  MIN_ITEMS,
  itemSeconds,
  sessionMinutes,
  buildSession,
  workoutContent,
} from './content/session.mjs';
export { WEEK_FLOOR_SETS, WEEK_TARGET_SETS, MAX_ITEMS, MAX_SETS, MAX_SETS_ADDED, setsByPattern, weekContent } from './content/week.mjs';
export { checkContent } from './content/check.mjs';
export { MAX_PROPOSED_ITEMS, contentBrief, proposedContent } from './content/propose.mjs';

// Words that describe a feeling, not something the person can see or count. A movement's `pass` may use none of them.
export const FEELING_WORDS = ['feel', 'feeling', 'sense', 'burn', 'burning', 'ache', 'sore', 'warm', 'tight', 'pump'];

/**
 * movementLibrary({}) -> { movements } : the words for every movement, for the workout page.
 * @returns {{ version: number, movements: Movement[] }}
 */
export const movementLibrary = () => ({ version: library.version, movements: MOVEMENTS });

/**
 * For tests: a movement whose `pass` names a feeling rather than something seen or counted.
 * @param {string} text
 * @returns {string[]}
 */
export const feelingWordsIn = (text) =>
  FEELING_WORDS.filter((w) => (/^[a-z]+$/.test(w) ? new RegExp(`\\b${w}\\b`, 'i').test(text) : text.includes(w)));

export { MOVEMENTS as LIBRARY } from './content/library.mjs';
