import Foundation

/// A block the calendar engine proposes. Nothing is written until the person confirms.
struct PreviewBlock: Codable, Equatable, Identifiable, Sendable {
    var id: PlanEntryID
    var sessionId: SessionID?
    var activity: ActivityKind
    var title: String
    var start: LocalTime
    var end: LocalTime
    var minutes: Int
    /// new, moved, resized or cancelled
    var status: String
    var reason: String
    /// Set on a rest day.
    var allDay: Bool?
}

extension PreviewBlock {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            id: try values.decode(PlanEntryID.self, forKey: .id),
            sessionId: try values.decodeIfPresent(SessionID.self, forKey: .sessionId),
            activity: try values.decode(ActivityKind.self, forKey: .activity),
            title: try values.decode(String.self, forKey: .title),
            start: try values.decode(LocalTime.self, forKey: .start),
            end: try values.decode(LocalTime.self, forKey: .end),
            minutes: try values.checked(.minutes, "out of range", ContractValues.blockMinutes.contains),
            status: try values.word(.status, from: ContractValues.BlockStatus.self),
            reason: try values.decode(String.self, forKey: .reason),
            allDay: try values.decodeIfPresent(Bool.self, forKey: .allDay))
    }
}
