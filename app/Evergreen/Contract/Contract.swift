import Foundation

// The shapes the rules behind the agent card work with: a snapshot of the
// person's plan, workouts and busy times goes in; what is done, and which
// workouts a meeting landed on, comes out.
// Dates are ISO 8601 with an offset; all calendar math uses `timeZone`.

/// A time window for one workout, before or after an agent action.
struct Slot: Codable, Hashable {
    var start: Date
    var end: Date
    var activityType: String
    /// Where it happens when that isn't the usual place; shown in the app only.
    var place: String? = nil

    var minutes: Int { Int((end.timeIntervalSince(start) / 60).rounded()) }
}

/// A time the person is busy on another calendar. Only the times leave the
/// phone, never the event's title or attendees.
struct Busy: Codable, Hashable, Sendable {
    var start: Date
    var end: Date
    /// Where the event is, when it says: used on the phone to tell a day out from a day at home, and never sent anywhere.
    var place: EventPlace? = nil
}

/// An event's place: the coordinate the calendar keeps for it, or only the text the person typed.
enum EventPlace: Codable, Hashable, Sendable {
    case coordinate(Coordinate)
    case text(String)
}

/// One workout on the plan: something the person added, or the tour's fixed week.
struct PlanItem: Codable, Hashable, Identifiable {
    var id: String
    var slot: Slot
}

/// A completed workout, from Apple Health.
struct Workout: Codable, Hashable, Identifiable {
    enum Source: String, Codable { case mock, health, demo }

    var id: String
    var activityType: String
    var start: Date
    var end: Date
    /// HealthKit effort score, 1–10 (`workoutEffortScore` or the estimated one).
    var effort: Double?
    var avgHeartRate: Int?
    var source: Source
    /// From Apple Health: kilometers covered (runs, walks, rides) and whether it was indoors.
    var distanceKm: Double? = nil
    var indoor: Bool? = nil

    var minutes: Double { end.timeIntervalSince(start) / 60 }
}

/// Something done to the plan: the person added or moved a workout, here or in
/// their calendar, or said yes to moving one off a meeting.
struct AgentAction: Codable, Hashable, Identifiable {
    enum Kind: String, Codable {
        case move, shrink, addWorkout
        /// A saved action of a kind this build doesn't know: shown as words only, it changes nothing on the plan.
        case note
    }

    /// How the id of a move off a meeting begins.
    static let meetingMovePrefix = "defend-"

    /// Whether the person said yes to moving a workout off a meeting (or an earlier build moved it by itself).
    var isOffAMeeting: Bool { id.text.hasPrefix(Self.meetingMovePrefix) }

    /// How the id of a move the person made in their calendar begins.
    static let calendarMovePrefix = "calendar-move-"
    var isFromTheCalendar: Bool { id.text.hasPrefix(Self.calendarMovePrefix) }

    var id: OperationID
    var kind: Kind
    /// Headline for `note` and `addWorkout` actions; the other kinds use their verb.
    var title: String?
    /// The plan item this action creates or changes.
    var planItemId: PlanEntryID?
    var before: Slot?
    var after: Slot?
    var reason: String
    var createdAt: Date
}

/// A plan item finished by a workout.
struct Completion: Codable, Hashable {
    var planItemId: PlanEntryID
    var workoutId: String
}

/// What the rules look at on a tick.
struct TickSnapshot {
    var now: Date
    var timeZone: String
    /// The plan after every applied action, so the rules see what's booked.
    var plan: [PlanItem]
    var workouts: [Workout]
    /// Actions the person undid.
    var undone: [AgentAction]
    /// The meetings the person keeps a workout beside (`MeetingClash.keys`); they aren't asked about again.
    var kept: Set<String>
    /// Busy times on the person's other calendars from the story day on, for
    /// slot defense. Empty without calendar access.
    var busy: [Busy]
}

struct TickResponse: Codable, Hashable {
    /// The workouts a meeting landed on. Looked for again on every tick and never kept.
    var clashes: [MeetingClash] = []
    var completions: [Completion]

    private enum CodingKeys: CodingKey { case completions }
}

extension JSONEncoder {
    static let contract: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return encoder
    }()
}

extension JSONDecoder {
    static let contract: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
