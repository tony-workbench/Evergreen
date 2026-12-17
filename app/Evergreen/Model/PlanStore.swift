import Foundation
import Observation
import SwiftData
import os

/// The saved plan: the run, every action applied to it and which of them
/// were undone, the plan those add up to, the person's answers to
/// suggestions, and the Evergreen calendar that follows the plan.
@Observable
@MainActor
final class PlanStore {
    @ObservationIgnored private var context: ModelContext
    /// Held so the store stays open as long as this class does. A context doesn't keep its container: when the
    /// container's maker lets go (a throwaway model's, when its screen goes), SwiftData resets the context and
    /// `run` can't be read any more, while a tick started by the last move is still working.
    @ObservationIgnored private var container: ModelContainer
    /// The saved run (see Storage.swift). SwiftData models are observable, so
    /// views that read through this class update when the run changes.
    private(set) var run: Run
    /// The saved store couldn't be opened when the app started (the phone was locked, or nothing on disk opened), so this
    /// is an empty store in memory standing in for it: nothing in it is kept, and `open` takes the saved one in its place later.
    private(set) var isStandIn: Bool
    /// A change waits to be written to the store: the phone is locked, or the last try failed. The next save writes it.
    private(set) var isUnsaved = false
    /// The last try to write the store failed.
    private(set) var saveFailed = false
    /// Writes the store to disk; tests give one that fails.
    @ObservationIgnored var write: @MainActor (ModelContext) throws -> Void = { try $0.save() }
    @ObservationIgnored let calendarSync: any PlanCalendar
    /// Whether the plan is also on the Evergreen calendar.
    private(set) var calendarAccess: CalendarAccess
    /// How the last write to the Evergreen calendar went.
    private(set) var calendarWrite = CalendarWrite.none
    /// Workouts whose event is gone from the calendar, while it isn't certain yet that the person deleted it.
    private(set) var missingOnCalendar: Set<String> = []
    /// Called with what the person changed on the Evergreen calendar, for the plan to take over.
    @ObservationIgnored var onCalendarEdits: (@MainActor ([CalendarEdit]) -> Void)?
    @ObservationIgnored private var calendarWritesRunning = 0
    @ObservationIgnored private var waitingForCalendar: [CheckedContinuation<CalendarWrite, Never>] = []

    // Copied out of SwiftData on every save, so views depend on this class
    // rather than on individual records. Without the copy, undoing a move
    // changed the stored record but Today didn't redraw until the next answer
    // from the rules differed from the last one.

    /// Every applied action, oldest first, undone ones included.
    private(set) var appliedActions: [AgentAction] = []
    private(set) var undoneIds: Set<String> = []
    private(set) var loggedWorkouts: [Workout] = []
    /// The person's answers to the planner's suggestions, by suggestion id.
    private(set) var suggestionAnswers: [String: SuggestionAnswer] = [:]

    /// Opens the saved run, or begins one on `today`.
    init(context: ModelContext, today: Date, calendarSync: any PlanCalendar, isStandIn: Bool = false) {
        self.calendarSync = calendarSync
        calendarAccess = calendarSync.access
        if let saved = Self.savedRun(in: context, today: today) {
            self.context = context
            container = context.container
            self.isStandIn = isStandIn
            run = saved
        } else {
            // The store opened but can't be read now. It isn't given a second run beside the one it holds.
            let empty = Storage.open(unlocked: false).container
            let fresh = Run(persona: .me, storyDay: today)
            empty.mainContext.insert(fresh)
            container = empty
            self.context = empty.mainContext
            self.isStandIn = true
            run = fresh
        }
    }

    /// The saved store in place of the stand-in, with what was changed on the stand-in meanwhile taken over; `save()`
    /// writes it. False when it can't be read yet.
    func open(_ saved: ModelContainer, today: Date, calendar: Calendar = .current) -> Bool {
        guard let found = Self.savedRun(in: saved.mainContext, today: today) else { return false }
        let made = MadeMeanwhile(run)
        container = saved
        context = saved.mainContext
        run = found
        isStandIn = false
        isUnsaved = false
        saveFailed = false
        copyOut()
        takeOver(made, calendar: calendar)
        return true
    }

    /// What was changed on a stand-in, read out of it before it goes.
    private struct MadeMeanwhile {
        /// In the order they were applied.
        let actions: [(action: AgentAction, isUndone: Bool)]
        let answers: [String: SuggestionAnswer]
        let workouts: [Workout]

        @MainActor
        init(_ run: Run) {
            actions = run.actions.sorted { $0.sequence < $1.sequence }.map { ($0.action, $0.undone) }
            answers = run.suggestionAnswers
            workouts = run.workouts.map(\.workout)
        }
    }

    /// Puts what was changed on the stand-in into the saved run, each thing once. A workout the saved plan already has that
    /// day (the stand-in couldn't show it) isn't added beside it, nor are the moves of it.
    private func takeOver(_ made: MadeMeanwhile, calendar: Calendar) {
        let planned = plan(on: [], calendar: calendar)
        let known = recordedIds
        var twice: Set<String> = []
        for (action, isUndone) in made.actions {
            let item = action.planItemId?.text ?? action.id.text
            if action.kind == .addWorkout, let slot = action.after,
                planned.contains(where: { $0.slot.activityType == slot.activityType && calendar.isDate($0.slot.start, inSameDayAs: slot.start) })
            {
                twice.insert(item)
            }
            guard !twice.contains(item), !(known.contains(action.id.text) && isUndone) else { continue }
            add(action)
            if isUndone { run.actions.first { $0.actionId == action.id.text }?.undone = true }
        }
        let answers = made.answers.filter { key, _ in !twice.contains { key.hasPrefix("\($0)|") } }
        if !answers.isEmpty { run.suggestionAnswers = run.suggestionAnswers.merging(answers) { _, new in new } }
        for workout in made.workouts { logWorkout(workout) }
    }

    /// The saved run, or a new one on `today` in a store that holds none. Nil when the store can't be read.
    private static func savedRun(in context: ModelContext, today: Date) -> Run? {
        // `save()` writes every change, so nothing is written behind it while the phone is locked.
        context.autosaveEnabled = false
        guard let runs = Logger.model.attempt("The saved day couldn't be read", { try context.fetch(FetchDescriptor<Run>()) }) else { return nil }
        if let saved = runs.first { return saved }
        let run = Run(persona: .me, storyDay: today)
        context.insert(run)
        return run
    }

    // MARK: The plan

    func isUndone(_ action: AgentAction) -> Bool { undoneIds.contains(action.id.text) }

    /// `base` with every applied, not-undone action on top: the sessions the
    /// person added and the moves of them. Undoing an action just drops it
    /// from this replay.
    func plan(on base: [PlanItem], calendar: Calendar) -> [PlanItem] {
        var items = base
        for action in appliedActions where !isUndone(action) {
            guard let id = action.planItemId?.text, let after = action.after else { continue }
            switch action.kind {
            case .move, .shrink:
                if let index = items.firstIndex(where: { $0.id == id }) { items[index].slot = after }
            case .addWorkout:
                items.append(PlanItem(id: id, slot: after))
            case .note:
                break
            }
        }
        // Days gone by drop off the plan; yesterday stays one more day, to see whether it happened.
        let from = calendar.date(byAdding: .day, value: -1, to: run.storyDay) ?? run.storyDay
        return items.filter { $0.slot.start >= from }.sorted { $0.slot.start < $1.slot.start }
    }

    // MARK: Changes (each is kept by the `save()` that follows it)

    /// The ids of every action in the log, saved or not yet.
    var recordedIds: Set<String> { Set(run.actions.map(\.actionId)) }

    /// Appends an action to the log, after everything already applied.
    func record(_ action: AgentAction) {
        let next = (run.actions.map(\.sequence).max() ?? -1) + 1
        let record = ActionRecord(action, sequence: next)
        context.insert(record)
        run.actions.append(record)
    }

    /// Keeps a workout in the store itself, once by its id: a session finished on the workout page that Apple Health
    /// couldn't take, so it still counts (the week, a missed day).
    func logWorkout(_ workout: Workout) {
        guard !run.workouts.contains(where: { $0.workoutId == workout.id }) else { return }
        let logged = LoggedWorkout(workout)
        context.insert(logged)
        run.workouts.append(logged)
    }

    /// Adds a workout. One that was added before and taken off again comes
    /// back as the same plan item, at this action's time.
    func add(_ action: AgentAction) {
        if let record = run.actions.first(where: { $0.actionId == action.id.text }) {
            record.undone = false
            record.after = action.after
        } else {
            record(action)
        }
    }

    /// Marks an action undone; for one that added a workout, every move of it since too, so adding it again starts at its own
    /// time. False when it isn't in the log or was undone already.
    func undo(_ action: AgentAction) -> Bool {
        guard let record = run.actions.first(where: { $0.actionId == action.id.text }), !record.undone else { return false }
        record.undone = true
        if action.kind == .addWorkout, let item = record.planItemId {
            for move in run.actions where move.planItemId == item { move.undone = true }
        }
        forgetAnswer(toAction: action.id.text)
        return true
    }

    /// Takes a workout off the plan for good: the action that added it and every move of it since. Gives what it took, for `putBack`.
    @discardableResult
    func takeOff(_ item: PlanItem) -> TakenOff {
        let records = run.actions.filter { !$0.undone && ($0.planItemId == item.id || $0.actionId == item.id) }
        for record in records { record.undone = true }
        return TakenOff(actions: records.map(\.actionId), answers: forgetAnswer(toAction: item.id))
    }

    /// What taking a workout off the plan undid: the actions behind it and the suggestion's answer.
    struct TakenOff: Codable, Equatable {
        var actions: [String]
        var answers: [String]
    }

    /// A workout that was taken off comes back as it was. False when its actions are gone.
    func putBack(_ taken: TakenOff) -> Bool {
        let records = run.actions.filter { taken.actions.contains($0.actionId) }
        guard !records.isEmpty else { return false }
        for record in records { record.undone = false }
        for key in taken.answers { run.suggestionAnswers[key] = SuggestionAnswer(accepted: true) }
        return true
    }

    /// Keeps the person's answer to a suggestion; nil takes the answer back.
    func answer(_ answerKey: String, _ answer: SuggestionAnswer?) {
        run.suggestionAnswers[answerKey] = answer
    }

    /// Undo on an added session takes it off the plan; the suggestion is open again.
    @discardableResult
    private func forgetAnswer(toAction id: String) -> [String] {
        let keys = suggestionAnswers.filter { $0.key.hasPrefix("\(id)|") && $0.value.accepted }.map(\.key)
        for key in keys { run.suggestionAnswers[key] = nil }
        return keys
    }

    /// Moves on to a new day. What the person added, moved and answered is
    /// kept (a run added on Monday for Thursday is still there on Tuesday);
    /// only the day's own state starts again.
    func startDay(_ day: Date) {
        run.storyDay = day
        run.clockMinutes = nil
        run.lastResponse = nil
        dropOldHistory(before: day.addingTimeInterval(-Self.historyKept))
    }

    /// How long a workout's actions and the answers to suggestions are kept once the workout is over.
    static let historyKept: TimeInterval = 90 * ClockUnits.day

    /// Lets go of what was done to workouts that were over before `date`, and of the answers to suggestions for before it.
    /// A workout with any later action keeps all of them, so the plan still adds up.
    func dropOldHistory(before date: Date) {
        let current = Set(run.actions.filter { max($0.createdAt, $0.after?.end ?? $0.createdAt) >= date }.map(\.workoutKey))
        for record in run.actions.filter({ !current.contains($0.workoutKey) }) {
            run.actions.removeAll { $0 === record }
            context.delete(record)
        }
        let answers = run.suggestionAnswers
        let kept = answers.filter { key, _ in
            guard let start = key.split(separator: "|").last.flatMap({ TimeInterval($0) }), start > 0 else { return true }
            return start >= date.timeIntervalSince1970
        }
        if kept.count != answers.count { run.suggestionAnswers = kept }
    }

    /// The history part of "Forget everything" (`KeptHistory`): the workout log, the workouts kept here, the day's answer, and
    /// the actions and answers about workouts that are over. What is still ahead on the plan stays.
    func forgetHistory(now: Date) {
        run.visitsData = nil
        run.lastResponse = nil
        for workout in run.workouts { context.delete(workout) }
        run.workouts = []
        dropOldHistory(before: now)
    }

    // MARK: The workout log

    /// The workout page's log. One an earlier build kept in the settings is taken into the store first, and leaves the
    /// settings only once the store has it.
    func workoutLog(importing settings: UserDefaults) -> WorkoutLog {
        guard !isStandIn else { return WorkoutLog() }
        if let old = settings.data(forKey: WorkoutLog.oldKey) {
            if !KeptWorkoutLog.isKept(in: run.visitsData) { run.keptWorkoutLog = KeptWorkoutLog(old: old) }
            if KeptWorkoutLog.isKept(in: run.visitsData), save() { settings.removeObject(forKey: WorkoutLog.oldKey) }
        }
        return run.keptWorkoutLog.log
    }

    /// Keeps the log, with anything beside it that couldn't be read. `save()` writes it.
    func keep(_ log: WorkoutLog) {
        var kept = run.keptWorkoutLog
        kept.log = log
        run.keptWorkoutLog = kept
    }

    // MARK: Saving

    /// Saves the run and refreshes what views read. With `toDisk` false (the phone is locked, so the store can't be
    /// written) the changes wait here for the next save. False when they couldn't be written.
    @discardableResult
    func save(toDisk: Bool = true) -> Bool {
        if toDisk { saveFailed = !writeToDisk() }
        isUnsaved = !toDisk || saveFailed
        copyOut()
        return !isUnsaved
    }

    /// Refreshes what views read from the run.
    private func copyOut() {
        let records = run.actions.sorted { $0.sequence < $1.sequence }
        appliedActions = records.map(\.action)
        undoneIds = Set(records.filter(\.undone).map(\.actionId))
        loggedWorkouts = run.workouts.map(\.workout).sorted { $0.start < $1.start }
        suggestionAnswers = run.suggestionAnswers
    }

    /// A change that couldn't be written is not rolled back: it stays in the context, and the person is told
    /// (`AppModel.storeProblem`).
    private func writeToDisk() -> Bool {
        do {
            try write(context)
        } catch {
            Logger.model.failed("The store couldn't be saved; the changes wait for the next save", error)
            return false
        }
        Logger.model.info("The store is saved")
        for file in container.configurations where !file.isStoredInMemoryOnly { Storage.lock(file.url) }
        return true
    }

    // MARK: The Evergreen calendar

    /// Asks for calendar access (onboarding, and "Turn on Calendar" before anyone has been asked).
    func requestCalendarAccess() async {
        await calendarSync.requestAccess()
    }

    /// Puts the plan on the calendar. Without access the plan stays in the app.
    /// `marks` adds a day's movement list to that day's strength event, so the system calendar shows what to do too, and
    /// marks the days done.
    func syncCalendar(_ plan: [PlanItem], calendar: Calendar, marks: CalendarEntry.Marks = CalendarEntry.Marks()) {
        calendarAccess = calendarSync.access
        guard calendarAccess == .on else {
            calendarWrite = .none
            missingOnCalendar = []
            return
        }
        // Only from the story day on, where the sync starts reading back: an earlier day's event stays as history, and its item
        // would otherwise be written again beside it each day.
        let current = plan.filter { $0.slot.end > run.storyDay }
        let entries = CalendarEntry.entries(CalendarEntry.Request(plan: current, calendar: calendar, marks: marks))
        calendarWritesRunning += 1
        calendarSync.sync(entries, from: run.storyDay) { [weak self] report in self?.calendarSynced(report) }
    }

    private func calendarSynced(_ report: CalendarReport) {
        calendarWritesRunning -= 1
        calendarWrite = report.write
        // With another sync already asked for, the plan may have moved on: that one reports what still stands.
        guard calendarWritesRunning == 0 else { return }
        if report.write == .written, missingOnCalendar != report.missing { missingOnCalendar = report.missing }
        if !report.edits.isEmpty { onCalendarEdits?(report.edits) }
        // Taking the changes over writes the calendar again; what waits here waits for that too.
        guard calendarWritesRunning == 0 else { return }
        let result = calendarWrite
        let waiting = waitingForCalendar
        waitingForCalendar = []
        for one in waiting { one.resume(returning: result) }
    }

    /// How the writes to the Evergreen calendar that are under way go; the last one's result when none is.
    func calendarSettled() async -> CalendarWrite {
        guard calendarWritesRunning > 0 else { return calendarWrite }
        return await withCheckedContinuation { waitingForCalendar.append($0) }
    }
}
