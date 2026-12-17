// Approach 4: hybrid. Rules draft the plan, a hard-rule check judges it, and constraint search takes over when the draft fails.
// The search's plan goes through the same check; when it fails too, the answer is an error and nothing is proposed.
// Only what the plan itself changed is judged; a clash that was already in the person's calendar is not the plan's fault.
import rules from './rules.mjs';
import search from './search.mjs';
import { planWith, replanWith } from '../engine.mjs';
import { violations } from '../check.mjs';
import { fail } from '../errors.mjs';

/** @import { CalendarResult, HostInput, Planned, Solver } from '../types.mjs' */

/** @param {Planned} planned */
const problems = ({ check }) =>
  violations(check.blocks, check)
    .filter((v) => check.changed.has(v.block) || check.changed.has(v.other))
    .map((v) => v.code);

/**
 * The first solver's plan that keeps every hard rule. Throws NoValidPlan when none does.
 * @param {(solver: Solver) => Planned} run
 * @returns {CalendarResult}
 */
function pick(run) {
  for (const solver of [rules, search]) {
    const planned = run(solver);
    if (!problems(planned).length) return { ...planned.out, state: { ...planned.out.state, used: solver.name } };
  }
  throw fail('NoValidPlan');
}

/**
 * @param {HostInput} input
 * @returns {CalendarResult}
 */
export const plan = (input) => pick((solver) => planWith(input, solver));
/**
 * @param {HostInput} input
 * @returns {CalendarResult}
 */
export const replan = (input) => pick((solver) => replanWith(input, solver));
export default { plan, replan };
