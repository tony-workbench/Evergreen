import Foundation

/// What the calendar engine is asked to do, in its own structured form.
struct CalendarIntent: Codable, Equatable, Sendable {
    /// add, move, resize, cancel or race
    var kind: String
    var activity: ActivityKind?
    /// The name of an `other` activity.
    var title: String?
    var minutes: Int?
    /// The planned session this is for.
    var sessionId: SessionID?
    var targetWorkoutId: PlanEntryID?
    var day: String?
    /// The last day that will do, when the person named more than one ("this weekend"); needs `day`.
    var dayTo: String?
    /// Days the person ruled out ("any day but Friday"): an added or moved workout never lands on one.
    var notDays: [String]?
    /// Local HH:MM bounds.
    var after: String?
    var before: String?
    var partOfDay: String?
    var raceDate: String?
    var distanceKm: Double?
    /// With `after`: at that time exactly ("at 4"), not merely no earlier ("after 4").
    var exact: Bool?
}

extension CalendarIntent {
    /// The engine's own rules for an intent, so one it would refuse is never built from an answer.
    init(from decoder: Decoder) throws {
        try KeyedDecodingContainer<CodingKeys>.refuseOthers(in: decoder)
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let day = "not a day"
        let clock = "not a clock time"
        self.init(
            kind: try values.word(.kind, from: ContractValues.IntentKind.self),
            activity: try values.decodeIfPresent(ActivityKind.self, forKey: .activity),
            title: try values.checkedIfPresent(.title, "empty or too long") { (1...ContractValues.longestTitle).contains($0.count) },
            minutes: try values.checkedIfPresent(.minutes, "out of range", ContractValues.intentMinutes.contains),
            sessionId: try values.decodeIfPresent(SessionID.self, forKey: .sessionId),
            targetWorkoutId: try values.decodeIfPresent(PlanEntryID.self, forKey: .targetWorkoutId),
            day: try values.checkedIfPresent(.day, day, ContractValues.isDay),
            dayTo: try values.checkedIfPresent(.dayTo, day, ContractValues.isDay),
            notDays: try values.checkedIfPresent(.notDays, "not one to six different days") { (days: [String]) in
                ContractValues.ruledOutDays.contains(days.count) && Set(days).count == days.count && days.allSatisfy(ContractValues.isDay)
            },
            after: try values.checkedIfPresent(.after, clock, ContractValues.isClock),
            before: try values.checkedIfPresent(.before, clock, ContractValues.isClock),
            partOfDay: try values.checkedIfPresent(.partOfDay, "not on the list") { ContractValues.PartOfDay(rawValue: $0) != nil },
            raceDate: try values.checkedIfPresent(.raceDate, day, ContractValues.isDay),
            distanceKm: try values.checkedIfPresent(.distanceKm, "out of range") { $0 > 0 && ContractValues.raceKm.contains($0) },
            exact: try values.decodeIfPresent(Bool.self, forKey: .exact))
        if kind == "add", activity == nil { throw values.refusal(.activity, "an add needs it") }
        if ["move", "resize", "cancel"].contains(kind), targetWorkoutId == nil { throw values.refusal(.targetWorkoutId, "a change needs it") }
        if kind == "race", raceDate == nil { throw values.refusal(.raceDate, "a race needs it") }
        if exact != nil, after == nil { throw values.refusal(.exact, "exact needs after") }
    }
}
