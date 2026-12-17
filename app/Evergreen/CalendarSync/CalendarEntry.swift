import Foundation

/// One event on the Evergreen calendar, as the plan says it should be.
/// The key goes in the event's URL field, so each plan item keeps its one event
/// from day to day, across launches and repeated ticks. `eventIdentifier` is
/// never used as a key.
struct CalendarEntry: Equatable, Sendable {
    static let scheme = "evergreen"
    /// The scheme events carried before the rename from Tracker++. They're
    /// still read as the app's own, so a sync takes them over instead of leaving
    /// a duplicate next to each new event.
    static let legacySchemes: Set<String> = ["trackerplusplus"]

    /// Whether an event URL is one of the app's plan keys, new or from before the rename.
    static func isAppKey(_ url: URL?) -> Bool {
        guard let scheme = url?.scheme else { return false }
        return scheme == Self.scheme || legacySchemes.contains(scheme)
    }

    /// The plan item an event is for: the end of its key. Earlier builds put the day before it
    /// (`evergreen://plan/2026-11-19/<id>`); those events are the same item's.
    static func itemId(_ key: URL) -> String { key.lastPathComponent }

    let key: URL
    let title: String
    let notes: String
    var start: Date
    var end: Date
    /// False while what the day holds isn't worked out yet: the notes on an event that is there are left as they are.
    var notesKnown = true
    /// The person made the event an all-day one.
    var isAllDay = false

    /// Whether the event's times can be a workout's. An all-day event, or one longer than a day, says no time to train at:
    /// it is left as it is, and the plan keeps its own time.
    var canBeAWorkout: Bool { !isAllDay && end > start && end.timeIntervalSince(start) <= ClockUnits.day }

    /// What a day's strength event carries beyond the plan: the movements of a home session, by day (YYYY-MM-DD), and the
    /// days whose home session is done, whose event says so in its title, at the time it was done when that is known,
    /// else where it was planned.
    struct Marks: Equatable, Sendable {
        var notes: [String: String] = [:]
        var done: Set<String> = []
        /// False until the movements are worked out since the app started, or since they were forgotten.
        var notesKnown = true
    }

    /// What the entries are made from: the plan, the calendar the days are read in, and the marks of the home sessions.
    struct Request {
        var plan: [PlanItem]
        var calendar: Calendar
        var marks = Marks()
    }

    /// One entry per plan item, keyed by the item's id alone, so tomorrow's sync finds the same event. A rest day is never written to the calendar.
    static func entries(_ request: Request) -> [CalendarEntry] {
        let calendar = request.calendar
        return request.plan.compactMap { item in
            guard Activity.kind(item.slot.activityType) != .rest, let key = URL(string: "\(scheme)://plan/\(item.id)") else { return nil }
            return CalendarEntry(
                key: key,
                title: title(item, marks: request.marks, calendar: calendar),
                notes: [String(localized: "Planned by Evergreen."), homeNotes(item, marks: request.marks, calendar: calendar)].compactMap { $0 }.joined(
                    separator: "\n"),
                start: item.slot.start,
                end: item.slot.end,
                notesKnown: request.marks.notesKnown || Activity.kind(item.slot.activityType) != .strength
            )
        }
    }

    private static func title(_ item: PlanItem, marks: Marks, calendar: Calendar) -> String {
        let isDone = Activity.kind(item.slot.activityType) == .strength && marks.done.contains(LocalTime(item.slot.start, in: calendar.timeZone).day)
        let name = Activity.title(item.slot)
        return isDone ? String(localized: "\(name) (done)") : name
    }

    private static func homeNotes(_ item: PlanItem, marks: Marks, calendar: Calendar) -> String? {
        guard Activity.kind(item.slot.activityType) == .strength else { return nil }
        return marks.notes[LocalTime(item.slot.start, in: calendar.timeZone).day]
    }
}
