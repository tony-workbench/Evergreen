import Foundation

/// One session of a proposed week, as it passes between the planning agent,
/// the check, the calendar agent and the screen.
struct PlanSession: Codable, Equatable, Identifiable, Sendable {
    /// Stable for the same day, activity and start.
    var id: SessionID
    /// YYYY-MM-DD
    var day: String
    var start: LocalTime
    /// 0 for a rest day, else 5 to 240.
    var minutes: Int
    var activity: ActivityKind
    /// easy, steady or hard
    var intensity: String
    /// One sentence, in plain words.
    var reason: String
    /// The keys of the memory rows it rests on.
    var basedOn: [String]

    /// The id of a session the app builds itself: "s-2026-11-09-run-1800", "s-2026-11-14-rest".
    static func id(day: String, activity: ActivityKind, start: LocalTime) -> SessionID {
        activity == .rest ? "s-\(day)-rest" : "s-\(day)-\(activity.rawValue)-\(start.clock.replacing(":", with: ""))"
    }
}

extension PlanSession {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(SessionID.self, forKey: .id),
            day: try values.checked(.day, "not a day", ContractValues.isDay),
            start: try values.decode(LocalTime.self, forKey: .start),
            minutes: try values.checked(.minutes, "out of range", ContractValues.sessionMinutes.contains),
            activity: try values.decode(ActivityKind.self, forKey: .activity),
            intensity: try values.word(.intensity, from: ContractValues.Intensity.self),
            reason: try values.checked(.reason, "empty") { !$0.isEmpty },
            basedOn: try values.decode([String].self, forKey: .basedOn))
    }
}
