// The planner's own shapes as JSDoc types, for the type check only: this file has no code. What crosses to the app is the
// contract's (contract/src/types.mjs). Times inside the planner are wall time (time.mjs), in milliseconds or as ISO text.

/** @typedef {import('../../../contract/src/types.mjs').CalendarIntent} CalendarIntent */
/** @typedef {import('../../../contract/src/types.mjs').CalendarResult} CalendarResult */

/** @typedef {{ start: string, end: string }} Span */
/** @typedef {Span & { id: string, title: string }} BusyEvent */

/**
 * A workout on the calendar the planner works on: one the person has, or one it proposes.
 * @typedef {object} Block
 * @property {string} id
 * @property {string} title
 * @property {string} activity
 * @property {string} start
 * @property {string} end
 * @property {Span} [was] where it was before this plan
 * @property {string} [group] workouts of one group belong together
 * @property {string} [sessionId]
 * @property {boolean} [allDay] a rest day: it takes no room
 * @property {boolean} [cancelled]
 * @property {boolean} [isNew]
 * @property {boolean} [moved]
 * @property {string} [reason]
 */

/**
 * What a free-slot search looks at.
 * @typedef {object} SlotOptions
 * @property {Span[]} [events]
 * @property {Block[]} [blocks]
 * @property {boolean} [meals] keep clear of meal times (the default)
 * @property {Set<number>} [notDays] days (their first millisecond) nothing may start on
 * @property {number[]} [window] the first and last minute of the day
 * @property {number} [limit] nothing ends after this time
 * @property {number} [step]
 */

/** @typedef {(from: number, length: number, options?: SlotOptions) => number | null} Finder */
/** @typedef {{ deadline: number, from?: number, variants?: number[][], apart?: boolean }} StepPlan */
/** @typedef {{ events: Span[], blocks?: Block[], now: string }} StepContext */
/** @typedef {{ s: number, minutes: number }} Step */
/** @typedef {{ name: string, finder: Finder, steps: (plan: StepPlan, context: StepContext) => Step[] }} Solver */

/**
 * The day and the time of day a request names. Minutes count from midnight.
 * @typedef {object} Hint
 * @property {number | null} day the first day that will do
 * @property {number} span how many days from it will do
 * @property {number | null} lo
 * @property {number | null} hi
 * @property {boolean} pad the window is for the start only
 * @property {boolean} exact
 * @property {boolean} meals
 * @property {string | null} clockLabel
 * @property {string | null} special
 * @property {string | null} part
 * @property {boolean} past the day named is over
 * @property {boolean} [timed]
 * @property {boolean} [any] a day or a time was named
 */

/**
 * What a sentence or a contract intent comes down to; `kind` says which fields are there.
 * @typedef {object} Intent
 * @property {string} kind
 * @property {string} [message]
 * @property {number | null} [day] the race day
 * @property {string} [target]
 * @property {string} [activity]
 * @property {string} [title]
 * @property {number} [minutes]
 * @property {number} [delta]
 * @property {Hint} [hint]
 * @property {number | null} [relative]
 * @property {string | null} [soft]
 * @property {string} [sessionId]
 * @property {number[]} [notDays] the days ruled out
 */

/** @typedef {{ activity: string, dow: number, hour: number }} UsualTime */

/**
 * What reading a request needs to know about the week.
 * @typedef {object} ReadContext
 * @property {number} nowMs
 * @property {Block[]} blocks
 * @property {string | null} [primary] the workout the talk is about
 * @property {string | null} [awaiting]
 * @property {(day: number) => string} [onDay]
 * @property {boolean} [ruledOut] the sentence also ruled a day out
 */

/** @typedef {{ nowWall: number, wall: (text: string) => string | null, local: (wall: number | string) => string }} Zone */
/** @typedef {{ now?: string, tzOffsetMinutes?: number, tzChanges?: { at: string, tzOffsetMinutes: number }[] }} ZoneInput */

/**
 * What the host sends (docs/PHONE.md).
 * @typedef {ZoneInput & {
 *   request?: string, intent?: CalendarIntent, plan?: CalendarResult, change?: Change,
 *   events?: (Partial<BusyEvent> & { minutes?: number })[],
 *   workouts?: (Partial<Block> & { minutes?: number })[],
 *   memory?: { slots?: { activity: string, weekday: number, hour: number }[], declined?: string[], paceMinPerKm?: number },
 *   hours?: { from?: string, to?: string },
 * }} HostInput
 */
/**
 * A drag, an answer or a follow-up on a proposal.
 * @typedef {{ type: string, id?: string, blockId?: string, start?: string, answerId?: string, text?: string, intent?: CalendarIntent }} Change
 */

/** @typedef {{ blockId: string, delta: number, items: string[], linked: boolean }} Pending */

/**
 * The state a proposal carries to the next one.
 * @typedef {object} PlanState
 * @property {string} kind
 * @property {string | null} primary
 * @property {Pending | null} pending
 * @property {string[]} declined
 * @property {string[] | null} chain
 * @property {string | null} limit
 * @property {string | null} race
 * @property {string | null} awaiting
 * @property {RuledOut | null} notDays
 */
/** @typedef {{ id: string, days: number[] }} RuledOut the days one workout may not land on */

/**
 * The host's input in wall time.
 * @typedef {object} World
 * @property {Zone} z
 * @property {number} nowMs
 * @property {number} today
 * @property {number} from
 * @property {BusyEvent[]} events
 * @property {Block[]} blocks
 * @property {UsualTime[]} usual
 * @property {string[]} declined
 * @property {number | null} pace
 * @property {number[]} hours
 * @property {string} now
 * @property {(t: number) => string} dayWord
 * @property {(t: number) => string} onDay
 */

/** @typedef {{ blocks: Block[], message: string, ask?: { text: string, answers: { id: string, label: string }[] } }} Done */

/** @typedef {{ code: string, block: string, other?: string, event?: string, after?: string }} Violation */
/** @typedef {{ events?: BusyEvent[], deadline?: number | null, chain?: string[], notDays?: RuledOut | null }} CheckContext */
/** @typedef {{ out: CalendarResult, check: CheckContext & { blocks: Block[], changed: Set<string> } }} Planned a proposal and what the last check needs */

/** @typedef {Error & { code: string, text: string }} PlanError */
/** @typedef {{ ok: false, error: { code: string, text: string } }} ErrorResult */

export {};
