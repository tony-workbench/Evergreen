import Foundation

/// The person's answers to the suggestions: added, not now, and taking either back.
extension WeekSuggestions {
    /// Suggested sessions the person hasn't answered yet. A session planned again
    /// after a "not now" is still offered in the list, but the person has
    /// answered for that day, so it isn't counted.
    var openSuggestions: [WeekPlan.Session] {
        (weekPlan?.sessions ?? []).filter {
            $0.kind == "addWorkout" && $0.after != nil && suggestionState($0) == .open && stopNote(for: $0) == nil
        }
    }

    func suggestionState(_ session: WeekPlan.Session) -> SuggestionState {
        if let answer = app.suggestionAnswers[AppModel.answerKey(session)] {
            return answer.accepted ? .added : .declined
        }
        guard let slot = session.after else { return .open }
        if app.homeDoneToday, isTodaysStrength(slot) { return .alreadyDone }
        let planned = app.plan.contains {
            $0.id != session.id && $0.slot.activityType == slot.activityType
                && app.calendar.isDate($0.slot.start, inSameDayAs: slot.start)
        }
        return planned ? .alreadyPlanned : .open
    }

    private func isTodaysStrength(_ slot: Slot) -> Bool {
        ActivityKind(healthType: slot.activityType) == .strength && LocalTime(slot.start, in: app.calendar.timeZone).day == app.todayISO
    }

    /// Today's home workout isn't done after all (taken back, or deleted in Apple Health): a week planned while it was
    /// done holds none for today, so it is planned again.
    func planTodayAgain() async {
        guard app.homeFocusToday != nil, !app.homeDoneToday,
            weekPlan?.sessions.compactMap(\.after).contains(where: isTodaysStrength) == false
        else { return }
        await reloadSuggestions()
    }

    /// "Add to plan": the session joins the plan and the calendar. Nothing goes into memory. `lastWrite` says how it went.
    func addToPlan(_ session: WeekPlan.Session) {
        guard suggestionState(session) == .open, let action = AppModel.action(adding: session, at: app.now) else {
            app.lastWrite = .failed
            return
        }
        lastDecline = nil
        app.store.add(action)
        app.store.answer(AppModel.answerKey(session), SuggestionAnswer(accepted: true))
        app.celebration += 1
        app.save()
        app.lastWrite = app.store.saveFailed ? .partlyWritten : .written
        Task { [app] in await app.tick() }
    }

    /// "Not now", one tap. A suggestion that rested on memory stops those
    /// facts and the week is asked for again without them; one that didn't is
    /// only hidden.
    func decline(_ session: WeekPlan.Session) async {
        guard suggestionState(session) == .open else { return }
        // Code decides what a "not now" stops: only the usual time this session is, never whatever else it cites.
        let keys = rejectableKeys(for: session)
        // Said from the row as it is now, before it is stopped and the week is planned again without this session.
        let note = keys.first.map {
            StopNote(text: String(localized: "Got it. I won’t plan around \(app.title(for: $0))."), answerKey: AppModel.answerKey(session))
        }
        app.store.answer(AppModel.answerKey(session), SuggestionAnswer(accepted: false, stopped: keys))
        app.save()
        lastDecline = note
        guard !keys.isEmpty else { return }
        for key in keys { await app.stop(key: key) }
        await reloadSuggestions()
    }

    /// "Not now" to several at once: all are answered, their usual times stopped, and the week planned again once.
    func decline(all sessions: [WeekPlan.Session]) async {
        var stopped: [String] = []
        for session in sessions where suggestionState(session) == .open {
            let keys = rejectableKeys(for: session).filter { !stopped.contains($0) }
            app.store.answer(AppModel.answerKey(session), SuggestionAnswer(accepted: false, stopped: keys))
            stopped += keys
        }
        app.save()
        for key in stopped { await app.stop(key: key) }
        if !stopped.isEmpty, weekPlan != nil { await planIfPossible() }
    }

    /// The memory keys a "not now" to this session stops: the usual times it is, by the hand-off's rule.
    func rejectableKeys(for session: WeekPlan.Session) -> [String] {
        guard let slot = session.after else { return [] }
        let start = LocalTime(slot.start, in: app.calendar.timeZone)
        let planned =
            plannedSessions.first { $0.id.text == session.id }
            ?? PlanSession(
                id: SessionID(session.id), day: start.day, start: start, minutes: slot.minutes, activity: ActivityKind(healthType: slot.activityType),
                intensity: "easy", reason: session.reason, basedOn: session.basedOn ?? [])
        return HandOff.keysToReject(planned, rows: app.memoryRows)
    }

    /// The "not now" that stopped memory facts behind this row's suggestion, if there is one:
    /// "Got it. I won't plan around Sunday 6 AM runs."
    func stopNote(for session: WeekPlan.Session) -> (text: String, answerKey: String)? {
        let made = app.suggestionAnswers.first { $0.key.hasPrefix("\(session.id)|") && !$0.value.accepted && !$0.value.stopped.isEmpty }
        guard let made, let key = made.value.stopped.first else { return nil }
        return (String(localized: "Got it. I won’t plan around \(app.title(for: key))."), made.key)
    }

    /// Undo of a "not now" that stopped memory: the facts are used again and the suggestion comes back.
    func undoDecline(_ answerKey: String) async {
        guard let answer = app.suggestionAnswers[answerKey], !answer.accepted else { return }
        // Restoring each usual time takes the answer back and plans the week again.
        for key in answer.stopped { await app.restore(key: key) }
        if app.suggestionAnswers[answerKey] != nil {
            app.store.answer(answerKey, nil)
            app.save()
            await reloadSuggestions()
        }
    }

    /// A usual time is in use again (Undo on Today, or Restore in What I remember): the "not now" that stopped it
    /// no longer stands, so its suggestion can come back, and the week is planned again.
    func restored(key: String) async {
        let taken = app.suggestionAnswers.filter { !$0.value.accepted && $0.value.stopped.contains(key) }.map(\.key)
        for answerKey in taken { app.store.answer(answerKey, nil) }
        if let note = lastDecline, taken.contains(note.answerKey) { lastDecline = nil }
        if !taken.isEmpty { app.save() }
        await reloadSuggestions()
    }

    /// Asks for the week again when one is on screen, so it reflects what memory now sends.
    private func reloadSuggestions() async {
        guard weekPlan != nil else { return }
        await planIfPossible()
    }
}
