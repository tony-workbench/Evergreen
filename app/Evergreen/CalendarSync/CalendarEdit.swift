import Foundation

/// What the person did to one of Evergreen's events in a calendar app: the plan follows it, and it is never written back.
struct CalendarEdit: Equatable, Sendable {
    enum Change: Equatable, Sendable {
        /// The event has another time or length now.
        case moved(start: Date, end: Date)
        /// The event was deleted.
        case removed
    }

    /// The plan item the event is for.
    let item: String
    let change: Change
}

/// What a sync of the Evergreen calendar found and did.
struct CalendarReport: Equatable, Sendable {
    var write: CalendarWrite
    /// What the person changed on the events since they were last written.
    var edits: [CalendarEdit] = []
    /// Plan items whose event is gone, while it isn't certain yet that the person deleted it (`CalendarChanges`).
    var missing: Set<String> = []
}

/// How the calendar was read for a sync.
struct CalendarReading: Sendable {
    var now = Date()
    /// Whether it is the calendar the last events were written on. A calendar made anew, or another account's, is empty
    /// because it is new, so nothing missing from it was deleted by the person.
    var isSameCalendar = true
}
