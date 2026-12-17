// Shoe wear from logged run distances.
import { dayOf, dayISO } from './pytime.mjs';
import { pyRound, pySum, pyFloat } from './pynum.mjs';

/** @import { Instant, ShoeCondition, Shoes, Workout } from './types.mjs' */

export const KM_PER_MILE = 1.609344;
// shortcut: every pair gets the life of a daily road trainer (about 400 miles). Racing shoes wear out sooner and sturdy ones
// later; replace when the app asks what kind of shoe it is.
export const DEFAULT_LIFE_KM = 650;
export const WORN_AT = 0.6;
export const REPLACE_AT = 0.85;

/**
 * @param {Workout[]} workouts
 * @returns {Workout[]} the runs of ten minutes or more
 */
export const runs = (workouts) => workouts.filter((w) => w.activityType === 'Running' && (w.durationMin ?? 0) >= 10);

/**
 * Wear of the current pair: miles before tracking plus every logged run since it was bought.
 * @param {Workout[]} workouts
 * @param {Shoes} shoes
 * @param {Instant} now
 * @param {number} [lifeKm]
 * @returns {ShoeCondition}
 */
export function condition(workouts, shoes, now, lifeKm = DEFAULT_LIFE_KM) {
  const counted = runs(workouts).filter((w) => dayOf(w.start) >= shoes.boughtOn && w.end.mic <= now.mic);
  const dist = counted.map((w) => w.distanceKm || 0);
  const runKm = pySum(dist);
  const km = shoes.startMiles * KM_PER_MILE + runKm;
  const share = km / lifeKm;
  const kmText = dist.some((d) => d) ? pyFloat(pyRound(runKm, 1)) : '0';
  return {
    km: pyRound(km, 1),
    miles: pyRound(km / KM_PER_MILE),
    lifeKm,
    percentLife: pyRound(share * 100),
    status: share >= REPLACE_AT ? 'replace' : share >= WORN_AT ? 'worn' : 'fresh',
    runsCounted: counted.length,
    why:
      `${pyRound(shoes.startMiles)} mi on the pair before tracking plus ${kmText} km from ${counted.length} logged runs since ` +
      `${dayISO(shoes.boughtOn)}: ${pyRound(share * 100)}% of a ${lifeKm} km life.`,
  };
}
