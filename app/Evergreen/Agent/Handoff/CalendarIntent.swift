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
    var sessionId: String?
    var targetWorkoutId: String?
    var day: String?
    /// The last day that will do, when the person named more than one ("this weekend"); needs `day`.
    var dayTo: String?
    /// Local HH:MM bounds.
    var after: String?
    var before: String?
    var partOfDay: String?
    var raceDate: String?
    var distanceKm: Double?
    /// With `after`: at that time exactly ("at 4"), not merely no earlier ("after 4").
    var exact: Bool?
}
