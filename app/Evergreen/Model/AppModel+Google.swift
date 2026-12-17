import Foundation

/// Connecting Google Calendar, and what follows from it: the days, the week and the suggestions are worked out again.
extension AppModel {
    func connectGoogle(show: (URL, _ scheme: String) async throws -> URL) async {
        guard await google.connect(show: show) else { return }
        await calendarSourcesChanged()
    }

    func disconnectGoogle() async {
        let refresh = google.disconnect()
        // At once, beside the planning, which can take a while.
        let end = Task { [google] in if let refresh { await google.endAtGoogle(refresh) } }
        await calendarSourcesChanged()
        await end.value
    }

    /// New events came in from Google: the plan, and the suggestions made without them.
    func googleEventsChanged() async {
        await tick()
        await week.renewPlacement()
        await checkHomeWeek()
        await planAroundCalendar()
    }

    private func calendarSourcesChanged() async {
        guard onDevice, onboarded else { return }
        await tick()
        await refreshBusy()
        await week.renewPlacement()
        if userRules.isOn { await refreshHomeWeek() }
        // The suggestions on screen were made without these events.
        await planAroundCalendar()
    }

    /// Plans the suggestions again when they were made from another calendar than the one read last: only a change in the
    /// hours a workout could go counts.
    func planAroundCalendar() async {
        // One being worked out may have read the calendar before the change.
        _ = await planTask?.value
        guard onDevice, weekPlan != nil else { return }
        let before = WeekCache.planning(busyForBases, now: now, calendar: calendar)
        if WeekCache.planning(busyCache, now: now, calendar: calendar) != before { await planIfPossible(quiet: true) }
    }
}
