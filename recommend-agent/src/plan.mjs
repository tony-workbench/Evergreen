// The guardrail for a week someone else proposed (the agent), and the numbers the agent needs to propose one.
// planContext works the numbers out; checkPlan applies every hard rule of the week planner to any plan.
import { InputError, WEEKDAY_NAMES, clock } from './pytime.mjs';
import { readMemory } from './memory.mjs';
import { NOUN } from './plan/words.mjs';

/** @import { MemoryInput, ProposedSession } from './types.mjs' */

export { DAY_START_HOUR, DAY_END_HOUR, EFFORT_OF, situation } from './plan/situation.mjs';
export { MIN_MINUTES, MAX_MINUTES, planContext } from './plan/context.mjs';
export { planBrief } from './plan/brief.mjs';
export { LOAD_SLACK, TAPER_RUN_MAX_MIN, checkPlan, checkWeek } from './plan/check.mjs';

/**
 * Why one session is in the week, in plain words, with the memory rows it rests on.
 * @param {{ action?: ProposedSession, session?: ProposedSession, memory?: MemoryInput }} args
 * @returns {{ text: string, basedOn: string[], memory: { key: string, found: boolean, text: string }[] }}
 */
export function explainAction(args) {
  const action = args?.action ?? args?.session;
  if (!action || typeof action !== 'object') throw new InputError('bad_action');
  const mem = readMemory(args.memory);
  const basedOn = Array.isArray(action.basedOn) ? action.basedOn.filter((k) => typeof k === 'string') : [];
  const reasons = Array.isArray(action.reasons) ? action.reasons.map((r) => r?.text).filter((t) => typeof t === 'string' && t) : [];
  const parts = reasons.length
    ? [...new Set(reasons)]
    : [typeof action.reason === 'string' && action.reason ? action.reason : 'This session is part of your usual week.'];
  const memory = basedOn.map((key) => {
    if (mem.stoppedKeys.includes(key))
      return { key, found: false, text: 'You asked to stop this habit, so it will not be suggested again.' };
    const slot = mem.slots.find((x) => x.key === key);
    const row = mem.rows.find((r) => r.key === key);
    if (slot) {
      const seen =
        Number.isInteger(slot.weeksSeen) && Number.isInteger(slot.weeksTotal)
          ? `, seen in ${slot.weeksSeen} of the last ${slot.weeksTotal} weeks`
          : '';
      const habit = slot.activity === 'other' ? (slot.label ?? 'a session') : `a ${NOUN[slot.activity]}`;
      return {
        key,
        found: true,
        text: `It comes from a habit in your memory: ${habit} on ${WEEKDAY_NAMES[slot.weekday]}s around ${clock(slot.hour)}${seen}.`,
      };
    }
    if (row)
      return {
        key,
        found: true,
        text:
          typeof row.statement === 'string' && row.statement ? `It comes from your memory: ${row.statement}` : 'It comes from your memory.',
      };
    return { key, found: false, text: 'The habit it came from is no longer in your memory.' };
  });
  return { text: [...parts, ...memory.map((x) => x.text)].join(' '), basedOn, memory };
}
