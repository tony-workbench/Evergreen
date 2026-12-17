// Every failure leaves the engine as { ok: false, error: { code, text } }; text is one plain sentence the app can show.
/** @import { ErrorResult, PlanError } from './types.mjs' */

const TEXT = {
  BadJSON: 'The input was not valid JSON.',
  BadInput: 'The input must be an object.',
  BadNow: 'The current time is missing or is not an ISO time.',
  BadRequest: 'I need a sentence or an intent to plan from.',
  BadPlan: 'The earlier proposal is missing or not valid.',
  BadChange: 'I do not know that change. Use a drag, an answer or a text change.',
  NoValidPlan: 'I could not find a way to do that without breaking the rest of your plan. Nothing was changed.',
  Error: 'Something went wrong while planning. Nothing was changed.',
};
/**
 * @param {string} code
 * @param {string} [text]
 * @returns {PlanError}
 */
export const fail = (code, text = TEXT[code] ?? TEXT.Error) => Object.assign(new Error(code), { name: 'PlanError', code, text });
/**
 * @param {unknown} e whatever was thrown
 * @returns {ErrorResult}
 */
export const errorOf = (e) => {
  const known = /** @type {PlanError | undefined} */ (e);
  return { ok: false, error: known?.name === 'PlanError' ? { code: known.code, text: known.text } : { code: 'Error', text: TEXT.Error } };
};
