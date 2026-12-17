import Foundation
import Observation
import os

/// The week's suggestions: planning them and what each rests on. The person's answers are in WeekSuggestions+Answers.swift,
/// placing an accepted session on the calendar in WeekSuggestions+Placement.swift. Nothing is on the plan until the person adds it.
@Observable
@MainActor
final class WeekSuggestions {
    /// The app model this is part of: the clock, the plan store, memory and the engines are read from it.
    @ObservationIgnored unowned let app: AppModel
    /// The planner's last answer, kept so Today can show a suggestion for today.
    var weekPlan: WeekPlan?
    /// True while the week is being planned, for the hero's waiting state.
    var planning = false
    /// Why the week couldn't be planned by the AI, in words for the person; nil when it could.
    var planProblem: String?
    /// The planning in flight, so two callers share one.
    @ObservationIgnored var planTask: Task<WeekPlan?, Never>?
    @ObservationIgnored var planGeneration = 0
    /// The agent's sessions behind the week on screen, for placing an accepted session.
    @ObservationIgnored var plannedSessions: [PlanSession] = []
    /// The last planned week and what it was planned from.
    @ObservationIgnored var weekCache: WeekCache?
    /// How many times the planning agent was asked for a week (tests count these).
    @ObservationIgnored var weeksPlanned = 0
    /// The busy times on the person's calendars when the week was last planned; the free-time bases come from these.
    var busyForBases: [Busy] = []
    /// Exactly what the planning agent was last sent about the person.
    var sentToAI = ""
    /// The memory key last answered "Not true for me", for its Undo.
    var rejectedBasis: String?
    /// The last "Not now" that stopped a usual time: its line ("Got it. I won't plan around Wednesday 7 AM runs.") and
    /// the answer Undo takes back. It does not depend on the week planned afterwards, and stays on Today until the person
    /// adds or declines something else, asks, undoes or restores it, or leaves the app.
    var lastDecline: StopNote?
    /// A calendar preview waiting for the person to confirm.
    var placement: Placement? {
        didSet {
            placementBasis = placement.map { _ in PlacementBasis(busy: app.busyForPlanning, plan: app.plan) }
            placementProblem = nil
        }
    }
    /// Why the last "Confirm" or "Add" didn't go through as shown, in words for the person; nil when it did.
    var placementProblem: String?
    /// What the calendar and the plan held when the preview on screen was made.
    @ObservationIgnored var placementBasis: PlacementBasis?
    /// A "Confirm" is being worked on, so a second tap doesn't write twice.
    @ObservationIgnored var confirming = false

    init(app: AppModel) {
        self.app = app
    }

    // MARK: What Today shows first

    /// The suggestion in Today's hero: the open one with the strongest personal basis.
    var topSuggestion: WeekPlan.Session? { rankedSuggestions.first }

    private var rankedSuggestions: [WeekPlan.Session] {
        let later = openSuggestions.filter { ($0.after?.start ?? .distantPast) > app.now }
        // The one that rests on the most of what is remembered comes first, then the soonest:
        // a general suggestion is never on top while a personal one is open.
        func strength(_ session: WeekPlan.Session) -> Int { Set(session.basedOn ?? []).intersection(usableKeys).count }
        let usableKeys = Set(app.memoryRows.filter(\.isUsable).map(\.key))
        return later.sorted {
            let a = strength($0)
            let b = strength($1)
            return a != b ? a > b : ($0.after?.start ?? .distantFuture) < ($1.after?.start ?? .distantFuture)
        }
    }

    /// What a suggestion rests on: its remembered lines and the free time on the calendar.
    func bases(for session: WeekPlan.Session) -> [Basis] {
        Basis.list(for: session, rows: app.memoryRows, busy: app.calendarAccess == .on || app.google.isConnected ? busyForBases : nil, calendar: app.calendar)
    }

    /// "Not true for me" on a memory basis: it is stopped, and the week is planned again without it.
    func rejectBasis(_ key: String) async {
        await app.stop(key: key)
        rejectedBasis = key
        await replan()
    }

    /// Undo of the last "Not true for me".
    func undoRejectBasis() async {
        guard let key = rejectedBasis else { return }
        rejectedBasis = nil
        await app.restore(key: key)
        await replan()
    }

    private func replan() async {
        guard weekPlan != nil else { return }
        await planIfPossible()
    }

    // MARK: Planning the week

    /// `loadWeekPlan` for callers that go on without a new week: why it couldn't be planned goes to the log (without an AI
    /// key that is the usual case, not a fault), and nil comes back.
    @discardableResult
    func planIfPossible(fresh: Bool = false, quiet: Bool = false) async -> WeekPlan? {
        do {
            return try await loadWeekPlan(fresh: fresh, quiet: quiet)
        } catch {
            if error == .notConnected {
                Logger.model.debug("No week planned: no AI connected")
            } else {
                Logger.model.failed("The week couldn't be planned", error)
            }
            return nil
        }
    }

    /// Plans the week: the planning agent proposes it from the memory table,
    /// the rules check it, and only a week that passed is kept. When the AI
    /// can't be reached, or its week fails twice, the week from the rules is
    /// used instead. Nothing is added to the plan here.
    @discardableResult
    func loadWeekPlan(fresh: Bool = false, quiet: Bool = false) async throws(PlanFailure) -> WeekPlan {
        guard app.aiConnected else { throw .notConnected }
        // One planning at a time: a second caller waits for the one in flight, unless it asks for a fresh week.
        if !fresh, let running = planTask {
            if let plan = await running.value { return plan }
            throw .unavailable
        }
        planGeneration += 1
        let generation = planGeneration
        // The task keeps the app model for as long as the planning runs.
        let task = Task { [app] in
            let plan = await app.week.planWeek(fresh: fresh, generation: generation, quiet: quiet)
            // Over before anyone waiting goes on, so none of them joins a planning that is done.
            if app.week.planGeneration == generation { app.week.planTask = nil }
            return plan
        }
        planTask = task
        let plan = await task.value
        guard let plan else { throw .unavailable }
        return plan
    }

    /// The planning itself. A result that a newer planning has overtaken is dropped.
    /// `quiet` keeps the week already on screen while the new one is worked out.
    func planWeek(fresh: Bool, generation: Int, quiet: Bool) async -> WeekPlan? {
        if !quiet { planning = true }
        defer { if planGeneration == generation { planning = false } }
        if !app.memoryRead { await app.syncMemory() }
        guard let loop = app.orchestrator() else {
            planProblem = String(localized: "I couldn’t plan your week on this phone just now.")
            return nil
        }
        let busy = await app.refreshBusy(fresh: fresh)
        let memory = await memoryToPlanFrom(loop)
        let basis = PlanBasis(rows: memory.rows, busy: busy, key: weekKey(rows: memory.rows, busy: busy))
        let planned = await week(from: loop, basis: basis, fresh: fresh)
        guard planGeneration == generation else { return nil }
        guard let plan = await show(planned, loop: loop, basis: basis, generation: generation) else { return nil }
        if memory.settles, !memory.settledFirst { settleMemoryAfterwards(loop, plannedFrom: basis.key) }
        return plan
    }

    /// What a week is planned from: the memory rows, the busy times and the key the two make with the day.
    private struct PlanBasis {
        let rows: [MemoryRow]
        let busy: [Busy]
        let key: String
    }

    /// The week is shown from the table as it stands, and the day's memory (once a day) is settled after it, so the
    /// person never waits for both. Only with nothing remembered yet does memory come first: there is nothing to plan from.
    private func memoryToPlanFrom(_ loop: Orchestrator) async -> (rows: [MemoryRow], settles: Bool, settledFirst: Bool) {
        let settles = Automatic.memory.isOn(app.settings)
        let rows = app.shown(await loop.memory.table())
        let settledFirst = settles && !rows.contains(where: \.isUsable)
        guard settledFirst else { return (rows, settles, settledFirst) }
        return (await settleMemory(loop), settles, settledFirst)
    }

    /// The same day, memory and calendar give the same week: the AI isn't asked again unless a fresh week is asked for.
    private func week(from loop: Orchestrator, basis: PlanBasis, fresh: Bool) async -> PlanAgent.Week {
        let kept = weekCache ?? WeekCache.load(from: weekCacheStore)
        if !fresh, let kept, kept.key == basis.key { return kept.week }
        return await newWeek(from: loop, basis: basis)
    }

    /// A week from the planning agent (or the rules when it can't answer), counted and logged.
    private func newWeek(from loop: Orchestrator, basis: PlanBasis) async -> PlanAgent.Week {
        let generation = app.forgetGeneration
        var week = await loop.recommend(rows: basis.rows, now: app.now)
        // With nothing to go on yet, two short walks to start from, said to be general.
        if week.sessions.isEmpty, app.historyDepth.isThin { week.sessions = await checkedStarters(rows: basis.rows) }
        weeksPlanned += 1
        if week.source == .rules { app.fallbacks["plan", default: 0] += 1 }
        Logger.model.notice("A week was planned from: \(self.app.sourcesText, privacy: .public)")
        app.log(week.source == .agent ? "Week planned: \(week.sessions.count) sessions" : "Week planned by my own rules")
        // Only the AI's own week is kept: a week from the rules is planned again next time, when the AI may answer.
        // One planned from what was forgotten meanwhile isn't kept either.
        if week.source == .agent, generation == app.forgetGeneration { WeekCache(key: basis.key, week: week).save(to: weekCacheStore) }
        return week
    }

    /// Puts the planned week on screen and keeps what it was planned from. Nil when a newer planning, or a "Forget", came meanwhile.
    private func show(_ week: PlanAgent.Week, loop: Orchestrator, basis: PlanBasis, generation: Int) async -> WeekPlan? {
        let brief = await loop.brief(rows: basis.rows, now: app.now)
        guard planGeneration == generation else { return nil }
        weekCache = week.source == .agent ? WeekCache(key: basis.key, week: week) : nil
        planProblem = week.keyProblem
        busyForBases = basis.busy
        sentToAI = brief
        app.memoryRows = basis.rows
        let plan = WeekPlan(week)
        // What goes on the plan carries the reason as it was shown: a "longest" the week doesn't bear out stays out.
        let reasons = Dictionary(plan.actions.map { ($0.id, $0.reason) }, uniquingKeysWith: { first, _ in first })
        plannedSessions = week.sessions.map { session in
            var shown = session
            shown.reason = reasons[session.id.text] ?? session.reason
            return shown
        }
        weekPlan = plan
        // Each day at home's focus, kept so a missed one can move to the next day at home.
        await app.rememberHomeWeek()
        return plan
    }

    /// What a planned week depends on: the day, what is remembered, and the busy times near the hours a workout could go.
    func weekKey(rows: [MemoryRow], busy: [Busy]) -> String {
        WeekCache.key(
            WeekCache.Basis(
                day: LocalTime(app.now, in: app.calendar.timeZone).day, rows: rows,
                busy: WeekCache.planning(busy, now: app.now, calendar: app.calendar), rules: app.rulesCacheText))
    }

    /// The day's memory update, with what it did written to the log. Returns the rows as they are afterwards.
    func settleMemory(_ loop: Orchestrator) async -> [MemoryRow] {
        let generation = app.forgetGeneration
        let consolidated = await loop.consolidate(now: app.now, outcomes: app.yesterdayOutcomes)
        let rows = app.shown(consolidated.rows)
        // The person forgot something meanwhile: nothing was written, so nothing is said to be updated.
        guard generation == app.forgetGeneration else { return app.memoryRows }
        if consolidated.run.source != .none {
            app.lastMemoryUpdate = app.now
            if consolidated.run.source == .rules { app.fallbacks["memory", default: 0] += 1 }
            app.log("Memory updated: \(rows.filter(\.isUsable).count) rows in use\(consolidated.run.source == .rules ? ", by my own rules" : "")")
        }
        return rows
    }

    /// Settles the day's memory with the week already on screen, and plans again only when what is remembered changed.
    private func settleMemoryAfterwards(_ loop: Orchestrator, plannedFrom key: String) {
        guard app.memoryTask == nil else { return }
        app.memoryTask = Task { [weak app] in
            guard let app else { return }
            let rows = await app.week.settleMemory(loop)
            guard !Task.isCancelled else { return }
            app.memoryTask = nil
            guard app.week.weekKey(rows: rows, busy: app.busyNow) != key else { return }
            app.memoryRows = rows
            await app.week.planIfPossible(quiet: true)
        }
    }

    /// The starting walks from the most to the least: how many, and how many minutes each.
    private static let starters: [(count: Int, minutes: Int)] = [(2, 30), (2, 20), (1, 20), (1, 15), (1, 10)]
    /// When they are: tomorrow and three days later, at six in the evening.
    private static let starterDays = [1, 4]
    private static let starterHour = 18

    /// Short walks to start from, for someone with no history yet: the most that passes the plan check, from two
    /// 30-minute walks down to one of 10 minutes. Nothing that fails the check is shown, so there may be none.
    func checkedStarters(rows: [MemoryRow]) async -> [PlanSession] {
        guard let rules = app.planRules else { return [] }
        for (count, minutes) in Self.starters {
            let sessions = Array(starterSessions(minutes: minutes).prefix(count))
            if await rules.checkPlan(sessions, summary: "", rows: rows, now: app.now).isEmpty { return sessions }
        }
        return []
    }

    /// Walks tomorrow evening and three days later.
    func starterSessions(minutes: Int) -> [PlanSession] {
        Self.starterDays.compactMap { offset in
            guard let day = app.calendar.date(byAdding: .day, value: offset, to: app.calendar.startOfDay(for: app.now)),
                let start = app.calendar.date(bySettingHour: Self.starterHour, minute: 0, second: 0, of: day)
            else { return nil }
            let time = LocalTime(start, in: app.calendar.timeZone)
            return PlanSession(
                id: PlanSession.id(day: time.day, activity: .walk, start: time), day: time.day, start: time, minutes: minutes, activity: .walk,
                intensity: "easy", reason: String(localized: "A short walk to start while I learn your routine."), basedOn: [])
        }
    }

    /// Where the planned week is kept between launches: nowhere for a throwaway or scripted model.
    private var weekCacheStore: UserDefaults? { app.onDevice && app.scriptedModel == nil ? app.settings : nil }

    /// Plans the week once, and again after the run is cleared.
    func loadSuggestionsIfNeeded() async {
        guard app.plannerAvailable, weekPlan == nil, Automatic.week.isOn(app.settings) else { return }
        await planIfPossible()
    }
}
