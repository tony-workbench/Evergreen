// Evergreen's three engines, the same files the iPhone app runs (app/Evergreen/Resources), called as the app calls them:
// JSON in, JSON out, nothing over the network.
import '../engines/calendar-phone.js';
import '../engines/recommend-phone.js';
import '../engines/memory-phone.js';

/**
 * Calls one of the engines' globals.
 *
 * @param {string} name - The global, such as `calendarPlan`.
 * @param {object} [input] - What it takes.
 * @returns {any} What it answers.
 */
export const call = (name, input = {}) => JSON.parse(globalThis[name](JSON.stringify(input)));
