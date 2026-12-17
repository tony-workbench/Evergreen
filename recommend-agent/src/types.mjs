// The engine's own shapes as JSDoc types, for the type check only: this file has no code. What crosses to the app is the
// contract's (contract/src/types.mjs). A day is a whole number (pytime.mjs), a weekday counts from Monday, 0.

/** @typedef {import('../../contract/src/types.mjs').Session} Session */
/** @typedef {import('../../contract/src/types.mjs').MemoryRow} MemoryRow */
/** @typedef {import('../../contract/src/types.mjs').UserRules} UserRules */
/** @typedef {import('../../contract/src/types.mjs').HomeDays} HomeDays */
/** @typedef {import('../../contract/src/types.mjs').ContentItem} ContentItem */
/** @typedef {import('../../contract/src/types.mjs').WorkoutContent} WorkoutContent */

/** @typedef {{ mic: number, off: number }} Instant microseconds since 1970 and the UTC offset in minutes */
/** @typedef {{ start: Instant, end: Instant, title?: string | null }} Busy */
/** @typedef {{ start: string, end: string, title?: string | null }} BusyInput */
/** @typedef {{ code: string, text: string }} Reason */

// ---- What the app sends ----

/**
 * @typedef {object} HistoryInput
 * @property {WorkoutInput[]} [workouts]
 * @property {{ date: string, sleepMin?: number | null, restingHeartRate?: number | null }[]} [daily]
 */
/**
 * @typedef {object} WorkoutInput
 * @property {string} activityType
 * @property {string} start
 * @property {string} end
 * @property {number | null} [durationMin]
 * @property {number | null} [avgHeartRate]
 * @property {number | null} [effort]
 * @property {number | null} [distanceKm]
 * @property {boolean | null} [indoor]
 */
/** @typedef {{ rows: Partial<MemoryRow>[] }} MemoryInput */
/** @typedef {{ key?: string | null, activity: string, weekday: number, hour: number, label?: string | null }} StoppedInput */
/** @typedef {{ boughtOn?: string, startMiles?: number, miles?: number, newPairArrives?: string }} ShoesInput */
/**
 * The context of a week: what every planning function reads.
 * @typedef {HomeDays & {
 *   now: string, tz?: string, history?: HistoryInput, memory?: MemoryInput, calendar?: BusyInput[], busy?: BusyInput[],
 *   stopped?: StoppedInput[], stoppedKeys?: string[], shoes?: ShoesInput, newPairArrives?: string, raceDate?: string, rules?: UserRules,
 * }} PlanInput
 */
/** @typedef {{ start: string, end: string, activityType: string }} CalendarChange */
/**
 * A proposed session, or a calendar action that adds one (`after`). `start` is ISO with an offset, or HH:MM on `day`.
 * @typedef {object} ProposedSession
 * @property {string} [id]
 * @property {string} [kind]
 * @property {string} [day]
 * @property {string} [start]
 * @property {number} [minutes]
 * @property {string} [activity]
 * @property {string | null} [intensity]
 * @property {string[]} [basedOn]
 * @property {string} [reason]
 * @property {{ code?: string, text?: string }[]} [reasons]
 * @property {CalendarChange | null} [after]
 */
/** @typedef {{ sessions?: ProposedSession[], actions?: ProposedSession[] }} ProposedPlan */

// ---- History, memory and shoes as the rules read them ----

/**
 * @typedef {object} Workout
 * @property {string} activityType
 * @property {Instant} start
 * @property {Instant} end
 * @property {number} durationMin
 * @property {number | null} [avgHeartRate]
 * @property {number | null} [effort]
 * @property {number | null} [distanceKm]
 * @property {boolean | null} [indoor]
 * @property {string} [label]
 */
/** @typedef {{ date: number, sleepMin: number | null, restingHeartRate: number | null }} DailySummary */
/**
 * @typedef {object} Signals
 * @property {number} load7
 * @property {number} loadWeeklyAvg28
 * @property {number | null} loadRatio
 * @property {number} loadCap
 * @property {number | null} sleep7Min
 * @property {number | null} sleep28Min
 * @property {number | null} rhr7
 * @property {number | null} rhr28
 * @property {string} [readiness]
 * @property {number} [plannedLoad]
 */
/** @typedef {{ activityType: string, minutes: number, hour: number, effort: number, label: string }} UsualWorkout */
/** @typedef {Map<number, UsualWorkout>} UsualWeek by weekday */
/** @typedef {{ usual: number | null, ratio: number | null, limit: number | null }} MinutesBudget */
/**
 * A usual time from memory.
 * @typedef {object} UsualSlot
 * @property {string} key
 * @property {number} weekday
 * @property {string} activity
 * @property {number} hour
 * @property {number | null} minutes
 * @property {string | null} label
 * @property {number | null} weeksSeen
 * @property {number | null} weeksTotal
 * @property {string} statement
 */
/** @typedef {{ key: string | null, activity: string, weekday: number, hour: number, label: string | null }} StoppedTime */
/**
 * @typedef {object} Memory
 * @property {boolean} given
 * @property {Partial<MemoryRow>[]} rows the rows in use
 * @property {string[]} keys
 * @property {string[]} stoppedKeys
 * @property {UsualSlot[]} slots
 * @property {UsualSlot[]} stoppedSlots
 * @property {(kind: string) => Partial<MemoryRow> | null} first
 */
/** @typedef {{ boughtOn: number, startMiles: number }} Shoes */
/**
 * @typedef {object} ShoeCondition
 * @property {number} km
 * @property {number} miles
 * @property {number} lifeKm
 * @property {number} percentLife
 * @property {string} status
 * @property {number} runsCounted
 * @property {string} why
 */
/**
 * @typedef {object} Idea
 * @property {string} id
 * @property {string} title
 * @property {string} kind
 * @property {string} activityType
 * @property {number | null} minutes
 * @property {string} intensity
 * @property {string} phase
 * @property {string} when
 * @property {string} quote
 * @property {string} sourceTitle
 * @property {string} source
 */

// ---- The person's rules and the week at home ----

/**
 * @typedef {object} Rules
 * @property {number[]} restWeekdays
 * @property {{ min: number, max: number }} session minutes
 * @property {{ from: number, to: number }} window minutes after midnight
 * @property {boolean} mornings
 * @property {string[]} equipment
 * @property {string[]} avoid
 * @property {Record<string, string>} movements
 */
/** @typedef {Map<number, string>} DayKinds what the phone said about a day: home, out or rest */
/**
 * @typedef {object} HomeInput
 * @property {Instant} now
 * @property {Busy[]} calendar
 * @property {Rules} rules
 * @property {DayKinds} dayKinds
 * @property {string[]} [carry]
 * @property {Map<number, string>} [queue]
 * @property {boolean} [doneToday]
 * @property {Map<number, number>} [offsets]
 */
/**
 * @typedef {object} HomeContext
 * @property {Instant} now
 * @property {number} today
 * @property {number} off
 * @property {Busy[]} calendar
 * @property {Rules} rules
 * @property {DayKinds} given
 * @property {string[]} carry
 * @property {Map<number, string>} queue
 * @property {boolean} doneToday
 * @property {Map<number, number>} offsets
 */
/** @typedef {{ day: number, kind: string, focus: string | null, first: number | null, fallbacks: number[] }} HomeDay times in microseconds */
/** @typedef {{ days: HomeDay[], homeDays: number, trainingDays: number, note: string | null }} HomeWeek */
/** @typedef {{ day: string, weekday: string, kind: string, focus: string | null, done?: boolean, first: string | null, fallbacks: string[] }} HomeDayView */
/** @typedef {{ days: HomeDayView[], homeDays: number, trainingDays: number, note: string | null }} HomeWeekView */

// ---- The week by rules ----

/**
 * What recommendWeek was asked, read.
 * @typedef {object} WeekRequest
 * @property {Instant} now
 * @property {Shoes | null} shoes
 * @property {number | null} newPairArrives
 * @property {number | null} raceDate
 * @property {Busy[]} busy
 * @property {MemoryInput | null} memory
 * @property {HistoryInput | null} history
 * @property {StoppedInput[] | null} stopped
 * @property {Rules | null} rules
 * @property {DayKinds} dayKinds
 * @property {HomeContext | null} home
 */
/**
 * A rule a session met; the other fields go with the code.
 * @typedef {{ code: string, hour?: number, daysToRace?: number, signals?: string[], percentLife?: number, to?: string, focus?: string }} Tag
 */
/**
 * @typedef {object} PlannedSession
 * @property {number} date
 * @property {string} activityType
 * @property {string} usualActivity
 * @property {number} minutes
 * @property {number} [effort]
 * @property {number} hour
 * @property {Instant} [start]
 * @property {Instant} [end]
 * @property {Tag[]} tags
 * @property {string} [usual]
 * @property {string | null} [label]
 * @property {string[]} [basedOn]
 * @property {Instant[]} [fallbacks]
 * @property {boolean} [race]
 */
/**
 * @typedef {object} WeekPlan
 * @property {PlannedSession[]} sessions
 * @property {Signals} signals
 * @property {ShoeCondition | null} condition
 * @property {Memory} memory
 * @property {string | null} memorySource
 * @property {string} historySource
 * @property {UsualWeek} week
 * @property {number | null} long
 * @property {HomeWeekView} [home]
 */
/**
 * @typedef {object} Suggestion
 * @property {string} id
 * @property {string} title
 * @property {string} kind
 * @property {string} activityType
 * @property {number} minutes
 * @property {string} when
 * @property {string | null} attachTo
 * @property {string} why
 * @property {{ title: string, name: string }} source
 * @property {string} quote
 * @property {true} optional
 */
/** @typedef {{ source: string, passage: string }} Citation */
/**
 * One planned session in the shape the app's calendar code reads.
 * @typedef {object} CalendarAction
 * @property {string} id
 * @property {string} kind
 * @property {string | null} sessionId
 * @property {string} title
 * @property {string} planItemId
 * @property {CalendarChange | null} after
 * @property {string} reason
 * @property {Reason[]} reasons
 * @property {number | null} points
 * @property {string} createdAt
 * @property {string[]} rules
 * @property {string[]} basedOn
 * @property {string | null} intensity
 * @property {Citation[]} evidence
 */
/**
 * @typedef {object} RecommendedWeek
 * @property {Session[]} sessions
 * @property {Record<string, Reason[]>} reasons by session id
 * @property {{ day: string, code: string, text: string }[]} notes
 * @property {string} summary
 * @property {Reason[]} summaryReasons
 * @property {Signals} signals
 * @property {CalendarAction[]} actions
 * @property {Suggestion[]} suggestions
 * @property {string[]} memoryUsed
 * @property {string | null} memorySource
 * @property {string} historySource
 * @property {boolean} live
 * @property {string} source
 * @property {ShoeCondition | null} condition
 * @property {HomeWeekView} [homeWeek]
 */

// ---- Checking a proposed week ----

/** @typedef {{ activity: string | null, minutes: number | null, hour: number, effort: number | null, key: string | null, label: string | null }} UsualDay */
/**
 * What the rules know about the person right now.
 * @typedef {object} Situation
 * @property {Instant} now
 * @property {number} today
 * @property {Memory} mem
 * @property {Busy[]} calendar
 * @property {StoppedTime[]} stopped
 * @property {string[]} stoppedKeys
 * @property {string[]} memoryKeys
 * @property {Workout[] | null} ws
 * @property {Map<number, UsualDay>} week by weekday
 * @property {number | null} long the weekday of the longest usual run
 * @property {number} days
 * @property {(day: number) => number} offOf
 * @property {string} [unit]
 * @property {number | null} [load7]
 * @property {number | null} [loadUsual]
 * @property {number | null} [loadCap]
 * @property {string[]} [tired]
 * @property {number | null} [usualDays]
 * @property {number} [streak]
 * @property {number} [maxSessions]
 * @property {MinutesBudget} [minutes]
 * @property {{ status: string, percentLife: number, miles: number, longestRunMin: number | null } | null} [shoe]
 * @property {number | null} [newPairArrives]
 * @property {number | null} [raceDate]
 * @property {Rules | null} [rules]
 * @property {DayKinds} [dayKinds]
 * @property {HomeContext} [home]
 * @property {HomeWeek} [homeWeek]
 */
/**
 * What reading one session needs of the situation; checkWeek has no more than this.
 * @typedef {Pick<Situation, 'now' | 'week'> & { offOf?: Situation['offOf'] }} ReadingContext
 */
/**
 * A proposed session as the checks read it, or only `index` and `error` when it can't be read.
 * @typedef {object} ReadSession
 * @property {number} index
 * @property {string} [error]
 * @property {string | null} [id]
 * @property {Instant} [start]
 * @property {Instant} [end]
 * @property {number} [day]
 * @property {number} [minutes]
 * @property {string | null} [activity]
 * @property {string} [raw]
 * @property {number} [effort]
 * @property {string[]} [basedOn]
 */
/** @typedef {{ day: string, start: string, end: string }} FreeSlot */
/** @typedef {{ code: string, action?: number, sessionId?: string, fix: string }} Hint */
/**
 * @typedef {object} PlanCheck
 * @property {boolean} pass
 * @property {{ code: string, text: string, sessionId?: string }[]} violations
 * @property {Hint[]} hints
 * @property {{ unit: string, planned: number, cap: number | null }} load
 */
/**
 * @typedef {object} Conflict
 * @property {string} code
 * @property {number} action
 * @property {string | null} id
 * @property {string | null} title
 * @property {string} start
 * @property {string} end
 * @property {string} text
 * @property {string} fix
 */

/** @typedef {{ weekday: number, weekdayName: string, activity: string, minutes: number | null, hour: number, intensity: string | null, basedOn: string[], label?: string | null }} UsualDayView */
/** @typedef {{ date: string, daysAway: number, taper: boolean, restDay: string }} RaceView */
/** @typedef {{ restWeekdays: number[], sessionMinutes: { min: number, max: number }, window: { from: string, to: string }, mornings: boolean, equipment: string[], avoid: string[] }} RulesView */
/**
 * The numbers planContext gives the agent.
 * @typedef {object} PlanNumbers
 * @property {string} now
 * @property {{ from: string, to: string, earliestStart: string }} window
 * @property {UsualDayView[]} usualWeek
 * @property {number | null} usualDaysPerWeek
 * @property {number} maxSessions
 * @property {number} mostDaysInARow
 * @property {number | null} usualMinutes
 * @property {number | null} minutesRatio
 * @property {number | null} maxMinutes
 * @property {string} loadUnit
 * @property {number | null} loadThisWeek
 * @property {number | null} loadUsual
 * @property {number | null} loadCap
 * @property {{ status: string, signals: string[], text: string }} readiness
 * @property {FreeSlot[]} freeSlots
 * @property {{ status: string, percentLife: number, miles: number, longestRunMin: number | null, newPairArrives: string | null } | null} shoe
 * @property {RaceView | null} race
 * @property {string | null} newPairArrives
 * @property {string[]} stoppedKeys
 * @property {string[]} memoryKeys
 * @property {{ weekday: number, weekdayName: string, activity: string, hour: number, label?: string | null }[]} stoppedSlots
 * @property {number[]} usuallyHardDays
 * @property {string[]} activities
 * @property {string[]} intensities
 * @property {Record<string, number>} limits
 * @property {RulesView} [rules]
 * @property {{ day: string, kind: string }[]} [days]
 * @property {HomeWeekView} [homeWeek]
 */

// ---- What goes into a session ----

/**
 * A movement of data/movements.json.
 * @typedef {object} Movement
 * @property {string} id
 * @property {string} name
 * @property {string} pattern
 * @property {string[]} equipment
 * @property {number} level
 * @property {boolean} entry
 * @property {boolean} gated
 * @property {string} pass
 * @property {string | null} easier
 * @property {string | null} harder
 * @property {{ down: number, hold: number, up: number } | null} [tempo]
 * @property {{ sets: number, reps?: number[], seconds?: number[] }} dose
 * @property {number} sides
 * @property {number} rest
 * @property {number} [load]
 */
/** @typedef {{ movementId: string, day: string, sets: number[], load: number | null, slow: boolean, tooHard: boolean }} DoneMovement */
/** @typedef {{ movementId: string, day?: string, sets: number[], load?: number | null, slow?: boolean, tooHard?: boolean }} DoneMovementInput */
/** @typedef {{ rules: Rules, history: DoneMovement[] }} Person */
/**
 * What a session's content is built from, as the app sends it.
 * @typedef {object} ContentInput
 * @property {string | null} [sessionId]
 * @property {string} [focus]
 * @property {number} [minutes]
 * @property {UserRules} [rules]
 * @property {DoneMovementInput[]} [history]
 * @property {Record<string, number>} [loads]
 * @property {number} [turn]
 * @property {number} [lastPain]
 * @property {boolean} [deload]
 */
/** @typedef {Omit<ContentItem, 'isNew'> & { isNew?: boolean }} TimedItem what the time of a movement needs */
/** @typedef {{ sessionId?: string | null, items: Pick<ContentItem, 'movementId' | 'sets'>[] }} SessionSets a session, for counting its sets */
/** @typedef {ContentInput & { sessions: ContentInput[] }} WeekContentInput */
/** @typedef {ContentInput & { content: { items: Partial<ContentItem>[] }, week?: SessionSets[], floor?: Record<string, number> }} CheckContentInput */
/** @typedef {ContentInput & { proposal: unknown, week?: SessionSets[], rulesWeek?: SessionSets[] }} ProposedContentInput `proposal` is a model's answer: anything may come */
/**
 * @typedef {object} SessionRequest
 * @property {Rules} rules
 * @property {string} focus
 * @property {number} minutes
 * @property {Record<string, number>} loads
 * @property {DoneMovement[]} history
 * @property {number} turn
 * @property {boolean} easeOff
 * @property {boolean} deload
 * @property {string | null} sessionId
 */
/** @typedef {{ code: string, text: string, movementId?: string }} ContentViolation */
/** @typedef {(code: string, text: string, movementId?: string) => void} AddContentViolation */
/** @typedef {{ pass: boolean, violations: ContentViolation[] }} ContentCheck */
/** @typedef {{ id: string, name: string, pattern: string, level: number, isNew: boolean, dose: { sets: number, reps?: number[], seconds?: number[] } }} MovementChoice */
/** @typedef {{ minutes: number, items: number[], maxNew: number, sets: number[], weekSets: { floor: number, aim: number[] } }} ContentTarget */

export {};
