import EventKit
import os

/// Keeps the plan on the app's own Evergreen calendar:
/// creates the calendar on iCloud, or on the phone without iCloud, and makes
/// its events match the plan from the story day on. It only ever touches
/// events that carry the app's URL key, and never the person's other calendars.
@MainActor
final class CalendarSync {
    nonisolated static let calendarTitle = "Evergreen"
    /// How far ahead a sync looks, in days; further when the plan does (`WrittenEvents.readEnd`).
    nonisolated static let window = 21

    private static let log = Logger(subsystem: "com.evergreentraining.app", category: "calendar")

    /// Reads the other calendars off the main thread, with an event store of its own.
    private let reader = EventReader()
    /// Writes the Evergreen calendar off the main thread, with an event store of its own.
    private let writer = EventWriter()
    /// The write asked for last; the next one waits for it.
    private var lastWrite: Task<Void, Never>?
    /// Set when the prompt grants access. `authorizationStatus` keeps reporting
    /// "not determined" for the rest of the launch after a grant (seen on the
    /// iOS 27 simulator), so the request's own answer is trusted too. A change
    /// made in Settings restarts the app, so it never needs this.
    private var grantedThisLaunch = false

    /// Called when anything on the phone's calendars changes, such as a meeting
    /// landing on a workout, so the agent can look again.
    var onChange: (@MainActor () -> Void)?

    init() {
        // CalendarSync lives as long as the app, so the observer is never removed.
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange?() }
        }
    }

    var access: CalendarAccess {
        if grantedThisLaunch { return .on }
        return switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .on
        case .notDetermined: .notAsked
        default: .off
        }
    }

    /// Full access, because slot defense has to read other calendars:
    /// write-only access can't see a meeting that lands on a workout. Returns whether access is on afterwards.
    @discardableResult
    func requestAccess() async -> Bool {
        do {
            grantedThisLaunch = try await EKEventStore().requestFullAccessToEvents()
        } catch {
            Self.log.failed("The calendar access request failed", error)
        }
        Self.log.info("Calendar access request granted: \(self.grantedThisLaunch)")
        return access == .on
    }

    /// Makes the calendar match `entries` from `storyDay` on, on `writer`, and says how it went and what the person changed
    /// there. Writes go one after another, in the order they were asked for.
    func sync(_ entries: [CalendarEntry], from storyDay: Date, done: @escaping @MainActor (CalendarReport) -> Void) {
        guard access == .on else {
            done(CalendarReport(write: .none))
            return
        }
        inTurn { [writer] in
            let result = await writer.sync(entries, from: storyDay, days: Self.window)
            done(result)
        }
    }

    /// Removes the app's own events around the story day, on `writer`.
    func removeAllEvents(around storyDay: Date) {
        guard access == .on else { return }
        inTurn { [writer] in await writer.removeAllEvents(around: storyDay) }
    }

    private func inTurn(_ work: @escaping @MainActor () async -> Void) {
        let before = lastWrite
        lastWrite = Task {
            await before?.value
            await work()
        }
    }

    // MARK: Slot defense

    /// The person's busy times on their other calendars for the synced window, for slot defense. Read on `reader`,
    /// off the main thread.
    func busyTimes(from storyDay: Date) async -> [Busy] {
        guard access == .on else { return [] }
        return await reader.busy(from: storyDay, days: Self.window, except: Self.calendarTitle)
    }

    /// All-day and free events that have a place, for telling days out from days at home. Read on `reader`.
    func placedEvents(from storyDay: Date) async -> [Busy] {
        guard access == .on else { return [] }
        return await reader.placed(from: storyDay, days: Self.window, except: Self.calendarTitle)
    }

    /// Whether there is anything on the person's own calendars in the synced window. Read on `reader`.
    func hasEvents(from storyDay: Date) async -> Bool {
        guard access == .on else { return false }
        return await reader.hasEvents(from: storyDay, days: Self.window, except: Self.calendarTitle)
    }

    nonisolated static let testMeetingScheme = "evergreen-demo"
    /// The schemes older builds marked their test meeting with, so one left behind is still cleared.
    nonisolated static let legacyTestMeetingScheme = "trackerplusplus-demo"
}
