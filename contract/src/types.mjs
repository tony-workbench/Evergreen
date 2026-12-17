// The contract's shapes as JSDoc types, for the type check only: this file has no code. The schemas in schemas/ are the
// source; tests/schemas.test.mjs fails when a type here lists other fields than its schema.

/**
 * @typedef {object} Session
 * @property {string} id
 * @property {string} day
 * @property {string} start
 * @property {number} minutes
 * @property {string} activity
 * @property {string} intensity
 * @property {string} reason
 * @property {string[]} basedOn
 */

/**
 * What a memory row says, by its kind; only the fields of that kind are there.
 * @typedef {object} MemoryData
 * @property {string} [activity]
 * @property {string} [label]
 * @property {number} [weekday]
 * @property {number} [hour]
 * @property {number} [minutes]
 * @property {number} [weeksSeen]
 * @property {number} [weeksTotal]
 * @property {number} [workoutsPerWeek]
 * @property {number} [minutesPerWeek]
 * @property {number} [minutes7d]
 * @property {number | null} [ratioToUsual]
 * @property {number} [hours7d]
 * @property {number} [hours28d]
 * @property {number} [bpm7d]
 * @property {number} [bpm28d]
 * @property {Record<string, number>} [byActivity]
 * @property {string} [about]
 * @property {string} [pattern]
 * @property {string} [item]
 * @property {number} [km]
 * @property {string | null} [boughtOn]
 * @property {string} [what]
 * @property {string | null} [date]
 * @property {string} [place]
 * @property {number} [gymWorkouts]
 * @property {number} [weeks]
 */

/**
 * @typedef {object} MemoryRow
 * @property {string} memoryId
 * @property {string} key
 * @property {string} slot
 * @property {string} group
 * @property {string} kind
 * @property {string} statement
 * @property {MemoryData} data
 * @property {string} state
 * @property {number} confidence
 * @property {string} since
 * @property {string} updated
 */

/**
 * @typedef {object} CalendarIntent
 * @property {string} kind
 * @property {string} [activity]
 * @property {string} [title]
 * @property {number} [minutes]
 * @property {string} [sessionId]
 * @property {string} [targetWorkoutId]
 * @property {string} [day]
 * @property {string} [dayTo]
 * @property {string[]} [notDays]
 * @property {string} [after]
 * @property {boolean} [exact]
 * @property {string} [before]
 * @property {string} [partOfDay]
 * @property {string} [raceDate]
 * @property {number} [distanceKm]
 */

/**
 * @typedef {object} PreviewBlock
 * @property {string} id
 * @property {string} [sessionId]
 * @property {string} activity
 * @property {string} title
 * @property {string} start
 * @property {string} end
 * @property {number} minutes
 * @property {string} status
 * @property {string} reason
 */

/**
 * @typedef {object} CalendarResult
 * @property {true} ok
 * @property {string} kind
 * @property {string} message
 * @property {PreviewBlock[]} proposed
 * @property {{ text: string, answers: { id: string, label: string }[] }} [question]
 * @property {string} undoToken
 * @property {string} [replaces]
 * @property {Record<string, any>} state opaque to everyone but the calendar engine
 */

/**
 * @typedef {object} Outcome
 * @property {string} sessionId
 * @property {string} day
 * @property {string} activity
 * @property {string} plannedStart
 * @property {boolean} done
 * @property {string} [actualStart]
 * @property {number} [actualMinutes]
 */

/**
 * @typedef {object} StoppedSlot
 * @property {string} [key]
 * @property {string} activity
 * @property {number} weekday
 * @property {number} hour
 */

/**
 * @typedef {object} UserRules
 * @property {number[]} [restWeekdays]
 * @property {{ min: number, max: number }} [sessionMinutes]
 * @property {{ from: string, to: string }} [window]
 * @property {boolean} [mornings]
 * @property {string[]} [equipment]
 * @property {string[]} [avoid]
 * @property {Record<string, string>} [movements]
 */

/**
 * @typedef {object} HomeDays
 * @property {Record<string, string>} [dayKinds]
 * @property {string[]} [carry]
 * @property {Record<string, string>} [queue]
 * @property {boolean} [doneToday]
 * @property {Record<string, string>} [dayOffsets]
 */

/**
 * @typedef {object} ContentItem
 * @property {string} movementId
 * @property {number} sets
 * @property {number[]} [reps]
 * @property {number[]} [seconds]
 * @property {number} [load]
 * @property {number} rest
 * @property {boolean} isNew
 * @property {boolean} [slow]
 */

/**
 * @typedef {object} WorkoutContent
 * @property {string | null} sessionId
 * @property {string} focus
 * @property {number} minutes
 * @property {ContentItem[]} items
 */

// ---- Shapes the hand-off functions use that have no schema of their own ----

/** @typedef {{ sessionId: string, day: string, activity: string, plannedStart: string }} PlanRecord */
/** @typedef {{ activityType?: string, activity?: string, start: string, durationMin: number }} HealthWorkout */
/** @typedef {{ slots: { key: string, activity: string, weekday: number, hour: number, minutes: number }[] }} CalendarMemory */

/** @typedef {Record<string, any>} Schema a JSON Schema, or a part of one */
/** @typedef {{ ok: boolean, errors: { path: string, message: string }[] }} Validation */

export {};
