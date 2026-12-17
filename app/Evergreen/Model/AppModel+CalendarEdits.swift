import Foundation
import os

/// What the person changes on the Evergreen calendar, in the Calendar app or in a calendar that syncs with it. The plan
/// takes it over as their choice: a workout they moved, made longer or shorter, or deleted there. The old time is never
/// written back (`CalendarChanges`).
extension AppModel {
    /// What a move made in the calendar says in the feed.
    nonisolated static let calendarReason = String(localized: "You changed it in your calendar.")

    /// Compares the plan with the Evergreen calendar and waits for it, so what the person changed there is on the plan.
    func readCalendarEdits() async {
        syncCalendar()
        _ = await store.calendarSettled()
        lookAgainAtMissingEvents()
    }

    /// The person's changes go into the plan, each as their own action, so the feed shows it and "Undo" takes it back.
    func takeOver(_ edits: [CalendarEdit]) {
        guard canReadKept, !store.isStandIn else { return }
        var changed = false
        for edit in edits {
            guard let item = plan.first(where: { $0.id == edit.item }) else { continue }
            switch edit.change {
            case .moved(let start, let end): changed = takeOverMove(of: item, to: start, end) || changed
            case .removed:
                takeOverRemoval(of: item)
                changed = true
            }
        }
        guard changed else { return }
        save()
        Task { await tick() }
    }

    private func takeOverMove(of item: PlanItem, to start: Date, _ end: Date) -> Bool {
        guard item.slot.start != start || item.slot.end != end else { return false }
        var after = item.slot
        (after.start, after.end) = (start, end)
        record(
            AgentAction(
                id: "\(AgentAction.calendarMovePrefix)\(UUID().uuidString)", kind: .move, planItemId: PlanEntryID(item.id),
                before: item.slot, after: after, reason: Self.calendarReason, createdAt: now))
        // A meeting that is there already is part of the choice.
        triggers.choose(item.id, after)
        log("You moved your \(Activity.noun(item.slot)) in your calendar")
        Task { await settleHomeDay(from: item.slot, to: after) }
        return true
    }

    private func takeOverRemoval(of item: PlanItem) {
        let taken = store.takeOff(item)
        calendarRemovals = calendarRemovals.filter { $0.id != item.id } + [CalendarRemoval(id: item.id, slot: item.slot, taken: taken)]
        CalendarRemoval.save(calendarRemovals, in: settings)
        forgetPastRemovals()
        log("You took your \(Activity.noun(item.slot)) off your calendar")
        if let day = homeDay(for: item.slot)?.day, day >= todayISO { Task { await skipDay(day, reason: "not_today") } }
    }

    /// A day at home's own session has another time: only that time reminds, and nothing moves it on. Moved to another day,
    /// the day it was on is skipped, as when it is moved here.
    func settleHomeDay(from before: Slot, to after: Slot) async {
        guard let day = homeDay(for: before)?.day, day >= todayISO, before.start != after.start else { return }
        let new = LocalTime(after.start, in: calendar.timeZone)
        if new.day == day { await pickTime(new.clock, day: day) } else { await skipDay(day, reason: "not_today") }
    }

    /// "Undo" on such a move: the day's reminders go back with it, and a day it had left trains again.
    func undoHomeDay(_ action: AgentAction) async {
        guard action.isOffAMeeting || action.isFromTheCalendar, let before = action.before, let after = action.after else { return }
        let day = LocalTime(before.start, in: calendar.timeZone).day
        guard homeDay(for: before) != nil, day >= todayISO else { return }
        if LocalTime(after.start, in: calendar.timeZone).day == day {
            await settleHomeDay(from: after, to: before)
        } else if workoutLog.didSkip(day) {
            await unskipDay(day)
        }
    }

    /// An event that isn't there is looked for once more when enough time has passed to be certain it was deleted.
    private func lookAgainAtMissingEvents() {
        guard !store.missingOnCalendar.isEmpty else { return }
        missingEventTask?.cancel()
        missingEventTask = Task { [weak self] in
            for wait in [CalendarEdit.certainAfter, CalendarEdit.certainWhenEmptyAfter - CalendarEdit.certainAfter] {
                do { try await Task.sleep(for: .seconds(wait + 1)) } catch { return }
                guard let self, !self.store.missingOnCalendar.isEmpty else { return }
                self.syncCalendar()
            }
        }
    }

    // MARK: Workouts deleted there

    /// The deleted workouts Today still speaks of: those whose time isn't over.
    var openRemovals: [CalendarRemoval] {
        _ = minute
        return calendarRemovals.filter { $0.slot.end > now }
    }

    /// "OK": it stays off the plan, and nothing more is said.
    func dismissRemoval(_ removal: CalendarRemoval) {
        calendarRemovals.removeAll { $0.id == removal.id }
        CalendarRemoval.save(calendarRemovals, in: settings)
    }

    /// One whose time is over can't be put back any more, so nothing of it is kept.
    func forgetPastRemovals() {
        let open = calendarRemovals.filter { $0.slot.end > now }
        guard open != calendarRemovals else { return }
        calendarRemovals = open
        CalendarRemoval.save(open, in: settings)
    }

    /// "Put it back": on the plan and the calendar as it was.
    func putBack(_ removal: CalendarRemoval) async {
        dismissRemoval(removal)
        guard store.putBack(removal.taken) else { return }
        save()
        let day = LocalTime(removal.slot.start, in: calendar.timeZone).day
        if homeDay(for: removal.slot) != nil, workoutLog.didSkip(day) { await unskipDay(day) }
        await tick()
    }
}
