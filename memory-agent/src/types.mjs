// The shapes the memory agent passes around, as JSDoc types for the type check. Nothing here runs. The wire shapes
// (memory rows, the table, outcomes, stopped slots) follow the shared contract: contract/schemas/*.schema.json.

/** @typedef {'run' | 'long_run' | 'walk' | 'strength' | 'yoga' | 'ride' | 'swim' | 'elliptical' | 'stretch' | 'rest' | 'other'} Activity */
/** @typedef {'routine' | 'body' | 'load' | 'response' | 'gear' | 'goal'} Group */
/** @typedef {'usual_slot' | 'weekly_volume' | 'load' | 'sleep' | 'resting_hr' | 'mix' | 'response' | 'gear' | 'goal' | 'training_place'} Kind */
/** @typedef {'candidate' | 'saved' | 'confirmed' | 'rejected' | 'superseded' | 'inactive'} State */
/** @typedef {'ADD' | 'NOOP' | 'MERGE' | 'SUPERSEDE' | 'REVIEW'} Op */

// ---------- results ----------

/** @typedef {{ code: string, text: string }} ErrorInfo */
/** @typedef {{ ok: boolean, error?: ErrorInfo }} Failure what `fail` returns: `ok` is false */
/**
 * What a call returns: `ok: true` with the fields of T, or `ok: false` with `error` and none of them.
 * @template T
 * @typedef {{ ok: boolean, error?: ErrorInfo } & Partial<T>} Result
 */
/**
 * The same for the fact store's own modules, whose error is a short message.
 * @template T
 * @typedef {{ ok: boolean, error?: string } & Partial<T>} StoreResult
 */
/** @typedef {{ code?: string, name?: string, message?: string }} ThrownError the fields read from something caught */

// ---------- the health snapshot and the facts ----------

/** @typedef {{ ms: number, date: string, hour: number }} Timestamp */
/** @typedef {{ date: string, steps?: number, restingHeartRate?: number, sleepMinutes?: { totalAsleep: number } }} DailySummary */
/**
 * @typedef {{ activityType: string, start: string, end: string, durationMin: number, effort?: number, indoor?: boolean,
 *   activeEnergyKcal?: number, heartRate?: Record<string, number> }} Workout
 */
/**
 * @typedef {{ exportDate: string, persona?: { key: string, name?: string, description?: string }, dailySummaries: DailySummary[],
 *   workouts: Workout[], target?: { workoutsPerWeek: number }, calendar?: { events: { title: string, start: string, end: string }[] } }} Snapshot
 */
/** @typedef {{ num: number, den: number }} Fraction */
/**
 * The fractions behind the rounded numbers of a fact.
 * @typedef {{ ratio?: Fraction, averageMinutesPerDay?: Fraction, averageMinutesPerWeek?: Fraction, averagePerWeek28?: Fraction, average7?: Fraction, average28?: Fraction,
 *   difference?: Fraction, baselineWorkoutsPerWeek?: Fraction, medianMinutesByActivity?: Record<string, Fraction> }} ExactNumbers
 */
/**
 * The numbers behind a fact or an evidence item. Which fields are there depends on its id (docs/CONTRACT.md).
 * @typedef {object} FactNumbers
 * @property {string} [date]
 * @property {string} [day]
 * @property {string} [from]
 * @property {string} [to]
 * @property {string} [asOf]
 * @property {string} [startedOn]
 * @property {string} [lastWorkoutDate]
 * @property {string} [activityType]
 * @property {string} [weekday]
 * @property {string} [basis]
 * @property {string} [direction]
 * @property {number} [workouts]
 * @property {number} [workouts7]
 * @property {number} [workouts28]
 * @property {number} [minutes]
 * @property {number} [shortWorkouts]
 * @property {number | number[]} [loggedDays]
 * @property {number} [unloggedDays]
 * @property {number} [windowDays]
 * @property {number} [daysOfData]
 * @property {number} [daysNeeded]
 * @property {number} [spanDays]
 * @property {number} [daysSinceLast]
 * @property {number} [gapDays]
 * @property {number} [rank]
 * @property {number} [of]
 * @property {number} [ratio]
 * @property {number} [percent]
 * @property {number} [percentOfTarget]
 * @property {number} [target]
 * @property {number} [threshold]
 * @property {number} [load7]
 * @property {number} [averagePerWeek28]
 * @property {number} [averageMinutesPerDay]
 * @property {number} [averageMinutesPerWeek]
 * @property {number} [highestPreviousDayMinutes]
 * @property {number} [baselineWorkoutsPerWeek]
 * @property {number} [average7]
 * @property {number} [average28]
 * @property {number} [difference]
 * @property {number} [logged7]
 * @property {number} [logged28]
 * @property {number[]} [perWeek]
 * @property {number} [slots]
 * @property {number} [hour]
 * @property {number} [hourEnd]
 * @property {boolean} [endsNextDay]
 * @property {boolean} [dayFinished]
 * @property {number} [weeks]
 * @property {number} [total]
 * @property {number} [morning]
 * @property {number} [afternoon]
 * @property {number} [evening]
 * @property {Record<string, number>} [byActivity]
 * @property {Record<string, number>} [medianMinutesByActivity]
 * @property {ExactNumbers} [exact]
 * @property {number} [workoutsPerWeek]
 * @property {number} [minutesPerWeek]
 * @property {number} [gymWorkouts]
 * @property {number} [km]
 * @property {boolean | number} [done] whether one session was done, or how many were
 * @property {number} [planned]
 * @property {number} [notDone]
 * @property {number} [actualMinutes]
 */
/** @typedef {{ id: string, group: string, text: string, numbers: FactNumbers, window: string }} Fact */
/** @typedef {{ types?: string[], keys?: { type: string, key: string }[] }} EngineSuppression */
/** @typedef {{ suppressed?: EngineSuppression, forgottenDays?: string[], dayMode?: 'auto' | 'completed' | 'in_progress' }} FactOptions */

// ---------- the fact store ----------

/** @typedef {'profile' | 'rolling' | 'preferences' | 'feedback' | 'history'} FileKind */
/**
 * One stored line. Only the constructors in src/store/facts.mjs make one.
 * @typedef {object} StoreFact
 * @property {'fact'} cls
 * @property {string} kind
 * @property {string} text
 * @property {string} key what the line states; a file holds one line per key
 * @property {string} [reason]
 * @property {string} [asOf]
 * @property {readonly { activity: string, count: number }[]} [items]
 * @property {readonly string[]} [activities]
 * @property {readonly string[]} [range] the first and last day an aggregate covers
 * @property {readonly string[]} [excludedDays]
 * @property {number} [excludedCount]
 */
/** @typedef {{ cls: 'source', text: string }} StoreSource where a stored line came from */
/** @typedef {{ facts: StoreFact[], sources: StoreSource[], text?: string }} StoreDocument */
/** @typedef {{ error?: string, facts?: StoreFact[], sources?: StoreSource[] }} ParsedDocument */
/** @typedef {{ weekday: number, hour: number }} WeekHour weekday 1 is Monday */
/** @typedef {{ activity: string, weekday: number, hour: number, recId: string, reason?: string }} ParsedAnswer */
/** @typedef {{ types: string[], keys: { type: string, key: string }[], days: string[] }} Suppressed */
/**
 * A multi-file change, written down before it starts so it can be finished after a stop.
 * @typedef {{ op: string, at: string, id?: string, ids?: string[], code?: string, typeId?: string, key?: string, kind?: string,
 *   reason?: string, reasons?: string[], why?: string, count?: number }} Journal
 */
/** @typedef {{ name: string, isDirectory: boolean, isSymbolicLink: boolean }} DirEntry */
/** @typedef {{ isFile: boolean, isDirectory: boolean, isSymbolicLink: boolean, dev: number, ino: number }} FileInfo */
/**
 * What the host provides: synchronous file access and a hash (src/store/node/io-node.mjs says what each must do).
 * @typedef {object} MemoryIO
 * @property {string} [platform]
 * @property {(path: string) => string} readFile
 * @property {(path: string, text: string) => void} writeFile
 * @property {(path: string) => void} fsyncFile
 * @property {(path: string) => void} fsyncDir
 * @property {(from: string, to: string) => void} rename
 * @property {(path: string) => void} remove
 * @property {(path: string) => void} mkdir
 * @property {(path: string) => FileInfo} lstat
 * @property {(path: string) => string} realpath
 * @property {(path: string) => DirEntry[]} readdir
 * @property {(text: string) => string} sha256
 */
/** @typedef {{ io?: MemoryIO } & Partial<Pick<MemoryIO, 'writeFile' | 'fsyncFile' | 'rename' | 'remove' | 'fsyncDir'>>} StoreOptions */
/** @typedef {import('./store/memory-store.mjs').MemoryStore} MemoryStore */

// ---------- the brief ----------

/** @typedef {{ group: 'routine' | 'body', id: string, key: string, text: string }} BriefLine */
/** @typedef {{ key: string, label: string }} StoppedLine */
/** @typedef {{ text: string, words: number, targetMet: boolean, lines: BriefLine[], stopped: StoppedLine[], facts: { kind: string, text: string }[] }} Brief */
/** @typedef {{ mode: string, day: string, wrote: string[], thin?: boolean }} Rolled */

// ---------- the memory agent ----------

/** @typedef {{ day: string, at: string | null }} Moment the completed day a change belongs to, and when it was made */
/**
 * What the app knows about one planned session (contract/schemas/outcome.schema.json).
 * @typedef {{ sessionId: string, day: string, activity: Activity, plannedStart: string, done: boolean, actualStart?: string, actualMinutes?: number }} Outcome
 */
/** @typedef {Outcome & { reported: string }} StoredOutcome `reported` is the day whose evidence shows it */
/** @typedef {{ item: string, name?: string, startedOn: string, km: number }} Gear */
/** @typedef {{ what: string, date?: string | null }} Goal */
/** @typedef {{ gear?: Gear[], goal?: Goal[] }} Extras what the person told the app that Health can't know */
/** @typedef {{ gear?: (Gear & { id: string })[], goal?: (Goal & { id: string })[] }} CleanExtras */
/** @typedef {Partial<Gear & Goal> & { day: string }} StoredExtra */
/**
 * A row's data, by kind (contract/schemas/memory-row.schema.json).
 * @typedef {object} RowData
 * @property {Activity} [activity]
 * @property {number} [weekday] 0 is Monday
 * @property {number} [hour]
 * @property {number} [minutes]
 * @property {number} [weeksSeen]
 * @property {number} [weeksTotal]
 * @property {string} [label]
 * @property {number} [workoutsPerWeek]
 * @property {number} [minutesPerWeek]
 * @property {number} [minutes7d]
 * @property {number | null} [ratioToUsual]
 * @property {number} [hours7d]
 * @property {number} [hours28d]
 * @property {number} [bpm7d]
 * @property {number} [bpm28d]
 * @property {Partial<Record<Activity, number>>} [byActivity]
 * @property {string} [about]
 * @property {string} [pattern]
 * @property {string} [item]
 * @property {number} [km]
 * @property {string | null} [boughtOn]
 * @property {string} [what]
 * @property {string | null} [date]
 * @property {'home'} [place]
 * @property {number} [gymWorkouts]
 * @property {number} [weeks]
 */
/** @typedef {{ slot: string, kind: Kind, data: RowData }} EvidenceSlot a slot an item can support, with the row data it would give */
/** @typedef {{ id: string, text: string, numbers: FactNumbers, window: string, slots: EvidenceSlot[] }} EvidenceItem */
/** @typedef {{ id: string, text: string, numbers: FactNumbers, window: string, slots: string[], supportDays: number }} ShownEvidence */
/** @typedef {{ memoryId: string, slot: string, statement: string, state: State, version: number, updated: string }} Neighbor */
/** @typedef {{ day: string, ids: string[] }} EvidenceRef */
/** @typedef {{ n: number, statement: string, data: RowData, confidence: number, day: string, evidence: EvidenceRef[] }} MemoryVersion */
/**
 * @typedef {{ id: string, slot: string, kind: Kind, state: State, since: string, updated: string, supersedes: string | null,
 *   supersededBy: string | null, versions: MemoryVersion[] }} Memory
 */
/** @typedef {{ id: string, memoryId: string, targetMemoryId: string | null, reason: string, day: string }} Question an open "Is this right?" */
/**
 * @typedef {{ n: number, day: string, at: string | null, actor: 'system' | 'user', op: string, memoryId?: string, slot?: string | null,
 *   from?: State | null, to?: State, version?: number, code?: string | null }} LogEntry
 */
/** @typedef {{ day: string, memoryId: string | null }} Stop */
/**
 * One person's agent.json.
 * @typedef {object} AgentState
 * @property {1} v
 * @property {string} user
 * @property {number} seq
 * @property {boolean} off
 * @property {Record<string, EvidenceItem[]>} evidence by day
 * @property {Record<string, StoredOutcome>} outcomes by session id
 * @property {Record<string, StoredExtra>} extras by `gear.<item>` or `goal.<what>`
 * @property {Record<string, string>} processed the hash of the evidence applied on each day
 * @property {Memory[]} memories
 * @property {Question[]} reviews
 * @property {LogEntry[]} events
 * @property {Record<string, Stop>} stopped by slot
 */
/**
 * What the model proposes for one slot. Nothing in it is trusted before the checks in src/agent/apply.mjs.
 * @typedef {{ op: Op, slot: string, statement: string, kind: Kind, numbers?: Record<string, number>, evidenceIds: string[],
 *   targetMemoryId?: string | null }} Proposal
 */
/** @typedef {{ proposals: Proposal[] }} ProposalAnswer */
/** @typedef {{ index: number, op: Op, slot: string, memoryId: string, version: number, guard?: string }} Applied */
/** @typedef {{ index: number, code: string, text: string }} Refusal */
/** @typedef {{ index: number | null, slot: string | null, code: string, text: string, fix: string }} CheckRefusal */
/** @typedef {{ day: string, alreadyDone: boolean, applied: Applied[], rejected: Refusal[], review: ReviewRow[] }} DailyApplied */
/** @typedef {{ day: string, alreadyDone: boolean, rejected: CheckRefusal[] }} DailyChecked */
/** @typedef {{ day: string, alreadyDone: boolean, evidence: ShownEvidence[], neighbors: Neighbor[] }} DailyEvidence */
/** @typedef {DailyEvidence & { system: string, user: string, schema: object }} DailyRequest */
/**
 * One row of the daily table (contract/schemas/memory-row.schema.json).
 * @typedef {{ memoryId: string, key: string, slot: string, group: Group, kind: Kind, statement: string, data: RowData, state: State,
 *   confidence: number, since: string, updated: string }} MemoryRow
 */
/** @typedef {{ ok: true, day: string, rows: MemoryRow[], text: string, words: number, leftOut: number }} MemoryTable */
/**
 * @typedef {{ reviewId: string, memoryId: string, key: string, slot: string, group: Group, kind: Kind, statement: string, data: RowData,
 *   question: string, reason: ErrorInfo, day: string, targetMemoryId: string | null, targetStatement: string | null }} ReviewRow
 */
/** @typedef {{ memoryId?: string, key?: string }} MemoryChoice a memory, by its id or its table key */
/** @typedef {{ memoryId: string | null, slot: string, state: State | null }} Changed */
/** @typedef {{ store: MemoryStore, io: MemoryIO, user: string }} AgentContext */

// ---------- the arguments of the calls ----------
// They arrive as JSON from the app, so any of them may be missing; each call checks what it needs.

/** @typedef {{ snapshot?: Snapshot, now?: string }} RollArguments */
/** @typedef {{ now?: string, outcomes?: Outcome[], snapshot?: Snapshot, extras?: Extras }} RequestArguments */
/** @typedef {{ now?: string, day?: string, proposals?: ProposalAnswer | Proposal[] }} ApplyArguments */
/** @typedef {MemoryChoice & { now?: string }} ChoiceArguments */
/** @typedef {{ what?: string, kind?: string, now?: string, day?: string, date?: string, key?: string, type?: string, snapshot?: Snapshot }} ForgetArguments */

export {};
