import Foundation
import os

/// The engines behind the agents and the loop that connects them. Everything
/// runs on the phone except the model, which is reached with the person's own key.
extension AppModel {
    /// The plan rules and the calendar engine, loaded once.
    nonisolated static let planBundle = JSBundle(resource: BundlePlanRules.resource)
    nonisolated static let calendarBundle = JSBundle(resource: BundleCalendar.resource)

    /// Busy times on the person's other calendars as last read; none when the calendar is off. Reading them is a calendar fetch, so it isn't done on every access.
    var busyNow: [Busy] { busyCache }

    /// `busyNow`, and the time Google was too full to be read for: it isn't known to be free, so nothing is planned there.
    var busyForPlanning: [Busy] { busyCache + unreadBusy }

    /// Whether a calendar was looked at, so a time may be called free.
    var calendarWasChecked: Bool { calendarAccess == .on || google.isConnected }

    /// Said beside a preview made without a calendar.
    static let calendarNotCheckedWords = String(localized: "I haven’t seen your calendar, so check that you’re free then.")

    /// How each source a week is planned from was last read, for the log.
    var sourcesText: String {
        let phone =
            switch calendarAccess {
            case .on: "read \(busyCache.count)"
            case .off: "not allowed"
            case .notAsked: "not asked"
            }
        let mine =
            !google.isConnected ? "off" : google.standing == .ended ? "ended" : google.problem != nil ? "failed" : unreadBusy.isEmpty ? "read" : "read in part"
        return "\(health.sourcesText), calendar \(phone), Google \(mine)"
    }

    /// Reads the calendar's busy times again (on a tick or a calendar change) and keeps them. Only the newest reading is
    /// kept: one that a later one overtook gives its caller what it read, and changes nothing.
    @discardableResult
    func refreshBusy(fresh: Bool = false) async -> [Busy] {
        guard onDevice else { return busyCache }
        busyReads += 1
        let mine = busyReads
        let day = storyDay
        let google = await google.events(from: day, calendar: calendar, fresh: fresh)
        let busy = Busy.together(await calendarSync.busyTimes(from: day), google.busy)
        let placed = Busy.together(await calendarSync.placedEvents(from: day), google.placed)
        let holdsEvents = await calendarSync.hasEvents(from: day)
        guard mine == busyReads else { return busy }
        // Today draws these, so they change only when the calendar did.
        if busy != busyCache { busyCache = busy }
        placedCache = placed
        unreadBusy = google.unread(from: day, calendar: calendar)
        let looksEmpty = calendarSync.access == .on && !holdsEvents && !self.google.isConnected && !settings.bool(forKey: Self.calendarEmptyKey)
        if looksEmpty != calendarLooksEmpty { calendarLooksEmpty = looksEmpty }
        // An event away from home makes its day a day out, so the days are worked out again with the calendar.
        await refreshDayKinds()
        return busyCache
    }

    /// Set once the person has said their calendar really is empty.
    static let calendarEmptyKey = "calendar_really_empty"

    /// "My calendar is empty": Today stops saying so.
    func calendarReallyIsEmpty() {
        settings.set(true, forKey: Self.calendarEmptyKey)
        calendarLooksEmpty = false
    }

    /// The plan rules over this person's Health history and calendar.
    var planRules: BundlePlanRules? {
        Optional(Self.planBundle).map {
            BundlePlanRules(
                bundle: $0, history: HistoryPayload(workouts: workouts, days: health.days, cal: calendar),
                busy: busyForPlanning, timeZone: calendar.timeZone,
                rules: userRules.isOn ? userRules : nil, dayKinds: dayKinds, carry: carry, queue: queue,
                doneToday: homeDoneToday)
        }
    }

    /// The calendar engine over this person's busy times and plan.
    var calendarEngine: BundleCalendar? {
        BundleCalendar(
            bundle: Self.calendarBundle, busy: busyForPlanning, planned: plan, timeZone: calendar.timeZone,
            hours: userRules.isOn ? userRules.planningHours : nil)
    }

    /// Yesterday's planned sessions and whether Health shows them done, for the memory agent.
    var yesterdayOutcomes: [Outcome] {
        guard let yesterday = calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: now)) else { return [] }
        let day = LocalTime(yesterday, in: calendar.timeZone).day
        let records = plan.map { item -> PlanRecord in
            let activity = ActivityKind(healthType: item.slot.activityType)
            let start = LocalTime(item.slot.start, in: calendar.timeZone)
            return PlanRecord(sessionId: SessionID(item.id), day: start.day, activity: activity, plannedStart: start)
        }
        let done = workouts.map {
            HealthWorkout(
                activityType: $0.activityType, start: LocalTime($0.start, in: calendar.timeZone).text,
                durationMin: $0.end.timeIntervalSince($0.start) / ClockUnits.minute)
        }
        return HandOff.outcomesFor(records, workouts: done, day: day)
    }

    /// The loop, when there is a model to think with and the engines loaded.
    func orchestrator() -> Orchestrator? {
        guard let model = languageModel, let memoryTable, let planRules, let calendarEngine else { return nil }
        let writer = ClosureWriter { @MainActor [weak self] blocks in self?.write(blocks) ?? false }
        return Orchestrator(
            memory: memoryTable, rules: planRules, calendar: calendarEngine, writer: writer,
            model: model, modelId: aiConnection.model, timeZone: calendar.timeZone)
    }

    /// Writes confirmed calendar blocks into the plan (the calendar follows
    /// the plan): a new block is added like any agent action, so Undo works;
    /// a moved or resized one moves its workout; a cancelled one is taken off.
    /// All of them or none: with one whose times can't be read, nothing is written and false comes back. `lastWrite` says
    /// how it went.
    func write(_ blocks: [PreviewBlock]) -> Bool {
        let timed = blocks.compactMap { block in
            block.start.date.flatMap { start in block.end.date.map { (block: block, start: start, end: $0) } }
        }
        guard !blocks.isEmpty, timed.count == blocks.count else {
            Logger.model.error("A confirmed change had a time that couldn't be read; nothing was written")
            lastWrite = .failed
            return false
        }
        for one in timed { placeConfirmed(one.block, from: one.start, to: one.end) }
        save()
        lastWrite = store.saveFailed ? .partlyWritten : .written
        return true
    }

    /// One confirmed block on the plan.
    private func placeConfirmed(_ block: PreviewBlock, from start: Date, to end: Date) {
        let id = block.sessionId?.text ?? block.id.text
        let existing = plan.first { $0.id == id || $0.id == block.id.text }
        switch block.status {
        case "cancelled":
            // Off the plan altogether, wherever it had been moved to.
            if let existing { remove(existing) }
        case "moved", "resized":
            // The block's own start and end: a resize changes the length.
            if let existing {
                move(existing, to: (start, end))
            } else if placement?.suggested?.id == id {
                // A suggestion that was moved before it was added joins the plan at its new time.
                addConfirmed(block, id: id, span: (start, end))
            }
        default:
            guard block.activity != .rest, existing == nil else { return }
            addConfirmed(block, id: id, span: (start, end))
        }
    }

    /// A new block added like any agent action, so Undo works.
    private func addConfirmed(_ block: PreviewBlock, id: String, span: (start: Date, end: Date)) {
        // An activity outside the list is kept by its own name, so the calendar and the rows can say it.
        let named = block.activity == .other ? Activity.label(block.title) : nil
        let slot = Slot(start: span.start, end: span.end, activityType: named ?? block.activity.healthType)
        store.add(
            AgentAction(
                id: OperationID(id), kind: .addWorkout, title: String(localized: "Added a \(slot.minutes)-minute \(Activity.noun(slot))"),
                planItemId: PlanEntryID(id), after: slot, reason: block.reason, createdAt: now))
    }
}
