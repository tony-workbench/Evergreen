import Foundation

/// Whether a planned session happened. Tomorrow's memory learns from these.
struct Outcome: Codable, Equatable, Sendable {
    var sessionId: SessionID
    var day: String
    var activity: ActivityKind
    var plannedStart: LocalTime
    var done: Bool
    var actualStart: LocalTime?
    var actualMinutes: Int?
}

extension Outcome {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            sessionId: try values.decode(SessionID.self, forKey: .sessionId),
            day: try values.checked(.day, "not a day", ContractValues.isDay),
            activity: try values.decode(ActivityKind.self, forKey: .activity),
            plannedStart: try values.decode(LocalTime.self, forKey: .plannedStart),
            done: try values.decode(Bool.self, forKey: .done),
            actualStart: try values.decodeIfPresent(LocalTime.self, forKey: .actualStart),
            actualMinutes: try values.checkedIfPresent(.actualMinutes, "out of range", ContractValues.blockMinutes.contains))
    }
}
