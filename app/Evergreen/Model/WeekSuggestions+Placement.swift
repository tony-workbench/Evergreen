import Foundation

/// Placing an accepted session on the calendar: the preview, the change of it, and the one Confirm that writes.
extension WeekSuggestions {
    /// "Add to plan" on a suggestion. The calendar is read first, so a meeting made since the week was planned counts.
    /// Nil when it needs an answer: a preview is up.
    @discardableResult
    func accept(_ session: WeekPlan.Session) async -> PlacementOutcome? {
        guard suggestionState(session) == .open else { return nil }
        placementProblem = nil
        await app.refreshBusy()
        let hasPassed = (session.after?.start ?? .distantFuture) <= app.now
        guard let planned = plannedSessions.first(where: { $0.id.text == session.id }), let loop = app.orchestrator(),
            let result = await loop.place(planned, rows: app.memoryRows, now: app.now)
        else {
            guard !hasPassed else { return said(.timePassed) }
            // No engine for this one (a break-in run, or it couldn't be placed): the time as suggested.
            addToPlan(session)
            return said(await reached(app.lastWrite))
        }
        guard !result.proposed.contains(where: hasPassed(_:)) else { return said(.timePassed) }
        guard result.isSimpleAdd, !hasPassed else {
            placement = Placement(sessionKey: AppModel.answerKey(session), result: result)
            // The suggested time is over: the preview is a later one.
            return hasPassed ? said(.timePassed) : nil
        }
        guard await loop.confirm(result) != nil else { return said(.failed) }
        accepted(AppModel.answerKey(session))
        return said(await reached(app.lastWrite))
    }

    /// Keeps an outcome's line for the screen.
    private func said(_ outcome: PlacementOutcome) -> PlacementOutcome {
        placementProblem = outcome.words
        return outcome
    }

    /// The outcome once the calendar has been written too: a change that didn't reach it isn't done.
    private func reached(_ outcome: PlacementOutcome) async -> PlacementOutcome {
        guard outcome == .written else { return outcome }
        return await app.store.calendarSettled() == .failed ? .partlyWritten : .written
    }

    /// A new or moved block whose time is over by now.
    private func hasPassed(_ block: PreviewBlock) -> Bool {
        guard ["new", "moved"].contains(block.status), block.allDay != true, let start = block.start.date else { return false }
        return start <= app.now
    }

    /// "Add" on a row that stands for several days: each is added in turn, and the days that were not are named. It stops at
    /// the first one that puts up a preview, since only one can wait for an answer.
    func accept(all sessions: [WeekPlan.Session]) async {
        var left: [WeekPlan.Session] = []
        for (index, session) in sessions.enumerated() where suggestionState(session) == .open {
            let shown = placement
            let outcome = await accept(session)
            guard placement == shown else {
                // The one on screen is there to be answered; the days after it are still to add.
                left += sessions.dropFirst(index + 1).filter { suggestionState($0) == .open }
                break
            }
            if outcome?.isOnPlan != true { left.append(session) }
        }
        if sessions.count > 1 { nameNotAdded(left) }
    }

    /// The days of the sessions that were not added, as the line on the screen; nothing when all were. A calendar that
    /// couldn't be written for the others is still said, in front.
    private func nameNotAdded(_ left: [WeekPlan.Session]) {
        guard !left.isEmpty else { return }
        let days = left.compactMap(\.after).map { SuggestionWords.weekday($0.start, app.calendar) }
        let named = String(localized: "Not added yet: \(days.formatted(.list(type: .and))). Add them again to try once more.")
        let unsaved = PlacementOutcome.partlyWritten.words
        placementProblem = [placementProblem == unsaved ? unsaved : nil, named].compactMap(\.self).joined(separator: " ")
    }

    /// "Add all": every open suggestion that simply fits is added; one that
    /// needs an answer or would move something else stays a suggestion, and its day is named.
    func acceptAll() async {
        placementProblem = nil
        await app.refreshBusy()
        guard let loop = app.orchestrator() else { return nameNotAdded(openSuggestions) }
        var added = 0
        var left: [WeekPlan.Session] = []
        for session in openSuggestions where suggestionState(session) == .open {
            // Each is placed against the plan as it stands after the ones before it.
            guard let planned = plannedSessions.first(where: { $0.id.text == session.id }),
                let result = await app.orchestrator()?.place(planned, rows: app.memoryRows, now: app.now), result.isSimpleAdd,
                !result.proposed.contains(where: hasPassed(_:)),
                await loop.confirm(result) != nil
            else {
                left.append(session)
                continue
            }
            app.store.answer(AppModel.answerKey(session), SuggestionAnswer(accepted: true))
            added += 1
        }
        guard added > 0 else { return nameNotAdded(left) }
        app.celebration += 1
        app.save()
        _ = said(await reached(app.lastWrite))
        nameNotAdded(left)
        Task { [app] in await app.tick() }
    }

    /// Confirms the preview on screen: only now is anything written. The calendar is read again first, and a preview
    /// whose time is over or was taken since is not written: a new one is shown for a time that was taken.
    @discardableResult
    func confirmPlacement() async -> PlacementOutcome {
        guard !confirming, placement != nil else { return app.lastWrite }
        confirming = true
        defer { confirming = false }
        return said(await confirm())
    }

    private func confirm() async -> PlacementOutcome {
        let tapped = placement
        await app.refreshBusy()
        // Reading the calendar takes a moment: a preview closed meanwhile is left closed, and one that came instead is the
        // person's to look at first.
        guard let placement else { return .dismissed }
        guard placement == tapped else { return .replaced }
        guard let loop = app.orchestrator() else { return .failed }
        guard !placement.result.proposed.contains(where: hasPassed(_:)) else { return .timePassed }
        if let basis = placementBasis, let taken = placement.result.proposed.first(where: { basis.isTaken($0, busy: app.busyForPlanning, plan: app.plan) }) {
            if let start = taken.start.date { await dragPlacement(taken.id, to: start) }
            return .timeTaken
        }
        let homeChanges = homeChanges(of: placement)
        guard await loop.confirm(placement.result) != nil else { return .failed }
        for change in homeChanges { await settle(change) }
        if placement.suggested != nil, placement.result.kind == "cancel", let key = placement.sessionKey {
            // A skipped suggestion is turned down for this once: nothing remembered is stopped, and nothing is celebrated.
            app.store.answer(key, SuggestionAnswer(accepted: false))
            app.save()
        } else if let key = placement.sessionKey {
            accepted(key)
        } else {
            app.celebration += 1
        }
        if self.placement == placement {
            self.placement = nil
            app.ask = .idle
        }
        let outcome = await reached(app.lastWrite)
        Task { [app] in await app.tick() }
        return outcome
    }

    /// Makes the preview on screen again from the calendar as it is now: it was made before the calendar could be read.
    func renewPlacement() async {
        guard let placement, let basis = placementBasis,
            let taken = placement.result.proposed.first(where: { basis.isTaken($0, busy: app.busyForPlanning, plan: app.plan) }),
            let start = taken.start.date
        else { return }
        await dragPlacement(taken.id, to: start)
    }

    /// What a preview does to a day at home's own session: the day it was on, and its new time that day, or nil when it leaves the day.
    private struct HomeChange {
        var day: String
        var clock: String?
    }

    private func homeChanges(of placement: Placement) -> [HomeChange] {
        placement.result.proposed.compactMap { block in
            guard
                let item = app.plan.first(where: { $0.id == block.id.text || $0.id == block.sessionId?.text })
                    ?? placement.suggested.flatMap({ $0.id == block.id.text ? $0 : nil }),
                let day = app.homeDay(for: item.slot)?.day
            else { return nil }
            switch block.status {
            case "cancelled": return HomeChange(day: day)
            case "moved", "resized": return HomeChange(day: day, clock: block.start.day == day ? block.start.clock : nil)
            default: return nil
            }
        }
    }

    /// The day's reminders and the week table follow the preview: only the new time reminds, or the day is skipped.
    private func settle(_ change: HomeChange) async {
        if let clock = change.clock { await app.pickTime(clock, day: change.day) } else { await app.skipDay(change.day, reason: "not_today") }
    }

    /// Leaves the preview without writing anything.
    func cancelPlacement() {
        placement = nil
    }

    /// One of the answers to the engine's question.
    func answerPlacement(_ answerId: String) async {
        await replan(["type": "answer", "answerId": .string(answerId)])
    }

    /// A proposed block dragged to another start.
    func dragPlacement(_ blockId: PlanEntryID, to start: Date) async {
        await replan(["type": "drag", "id": .string(blockId.text), "start": .string(LocalTime(start, in: app.calendar.timeZone).text)])
    }

    /// A planned workout dragged to another start: asks the engine to move it, as a preview.
    func dragWorkout(_ item: PlanItem, to start: Date) async {
        guard let engine = app.calendarEngine else { return }
        let time = LocalTime(start, in: app.calendar.timeZone)
        let intent = CalendarIntent(kind: "move", targetWorkoutId: PlanEntryID(item.id), day: time.day, after: time.clock, exact: true)
        if let result = await engine.plan(intent, memory: calendarMemory, now: app.now), !result.proposed.isEmpty || result.question != nil {
            placement = Placement(sessionKey: nil, result: result)
        }
    }

    /// The person's usual times and what they turned down, for the calendar engine.
    var calendarMemory: CalendarMemory { HandOff.rowsToCalendarMemory(app.memoryRows) }

    private func replan(_ change: JSONValue) async {
        guard let current = placement, let engine = app.calendarEngine?.including(current.suggested),
            let result = await engine.replan(current.result, change: change, memory: calendarMemory, now: app.now)
        else { return }
        placement = Placement(sessionKey: current.sessionKey, result: result, suggested: current.suggested)
    }

    private func accepted(_ answerKey: String) {
        app.store.answer(answerKey, SuggestionAnswer(accepted: true))
        app.celebration += 1
        app.save()
        Task { [app] in await app.tick() }
    }
}
