// The movement library and the numbers a session and a week are built within.
import library from '../../data/movements.json' with { type: 'json' };

/** @import { Movement } from '../types.mjs' */

export const MOVEMENTS = library.movements;
const BY_ID = new Map(MOVEMENTS.map((m) => [m.id, m]));
/**
 * @param {string} id
 * @returns {Movement | null}
 */
export const movementOf = (id) => BY_ID.get(id) ?? null;

export const MAIN_PATTERNS = ['lower_push', 'lower_pull', 'upper_push', 'upper_pull'];

// The chains: each movement's root (the first one with no easier), so "the squat chain" is one thing.
const ROOT = new Map();
for (const m of MOVEMENTS) {
  let r = m;
  while (r.easier) r = BY_ID.get(r.easier);
  ROOT.set(m.id, r.id);
}
/**
 * @param {string} id
 * @returns {string | null} the id of the first movement of its chain
 */
export const chainOf = (id) => ROOT.get(id) ?? null;

export const PATTERN_WORDS = {
  lower_push: 'legs pushing',
  lower_pull: 'hips and the back of the legs',
  upper_push: 'upper-body pushing',
  upper_pull: 'upper-body pulling',
  core: 'the middle of the body',
  snack: 'short pieces',
};
