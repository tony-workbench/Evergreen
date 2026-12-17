// Times in the page. Its day is made up, so a time is the wall clock in milliseconds, read and written without a time zone;
// the engines get it with the fixed offset below. No date is ever shown, only weekdays and hours.

export const MINUTE = 60000;
export const HOUR = 60 * MINUTE;
export const DAY = 24 * HOUR;
const OFFSET = '-08:00';
/** Minutes east of UTC, as the calendar engine takes it. */
export const OFFSET_MINUTES = -480;

/** The page's day, a Wednesday, and its time, ten in the morning. */
export const TODAY = Date.UTC(2026, 10, 18);
export const NOW = TODAY + 10 * HOUR;

export const WEEKDAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/** @param {number} time @returns {number} The midnight its day starts with. */
export const dayStart = (time) => Math.floor(time / DAY) * DAY;
/** @param {number} time @returns {string} `YYYY-MM-DD`, for the engines. */
export const isoDay = (time) => new Date(time).toISOString().slice(0, 10);
/** @param {number} time @returns {string} ISO 8601 with the offset, for the engines. */
export const iso = (time) => new Date(time).toISOString().slice(0, 19) + OFFSET;
/** @param {string} text @returns {number} The time an engine wrote. */
export const parse = (text) => Date.parse(`${text.slice(0, 19)}Z`);
/** @param {number} time @returns {number} Monday 0 to Sunday 6. */
export const weekdayIndex = (time) => (new Date(time).getUTCDay() + 6) % 7;
/** @param {number} time @returns {string} "Thursday". */
export const weekday = (time) => WEEKDAYS[weekdayIndex(time)];
/** @param {number} time @returns {number} The hour with its minutes as a fraction. */
export const hourOf = (time) => (time - dayStart(time)) / HOUR;
/** @param {number} time @returns {string} "07:00", for the engines. */
export const clock24 = (time) => iso(time).slice(11, 16);

const parts = (time) => {
  const minutes = Math.round(hourOf(time) * 60);
  const hour = Math.floor(minutes / 60) % 24;
  return { twelve: hour % 12 || 12, minute: String(minutes % 60).padStart(2, '0'), half: hour < 12 ? 'AM' : 'PM' };
};
/** @param {number} time @returns {string} "7:45 AM", as on the plan's rows. */
export function clock(time) {
  const { twelve, minute, half } = parts(time);
  return `${twelve}:${minute} ${half}`;
}
/** @param {number} time @returns {string} "7" or "7:45". */
export function bareHour(time) {
  const { twelve, minute } = parts(time);
  return minute === '00' ? `${twelve}` : `${twelve}:${minute}`;
}
/** @param {number} time @returns {string} "7 AM" or "7:45 AM". */
export const hourWords = (time) => `${bareHour(time)} ${parts(time).half}`;
/** @param {number} time @returns {string} "noon", else as `hourWords`. */
export const timeWords = (time) => (hourOf(time) === 12 ? 'noon' : hourWords(time));
/** @param {number} from @param {number} to @returns {string} "5–5:45 PM", "11 AM–2 PM". */
export const span = (from, to) =>
  parts(from).half === parts(to).half ? `${bareHour(from)}–${hourWords(to)}` : `${hourWords(from)}–${hourWords(to)}`;
