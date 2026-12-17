/// How writing the plan to the Evergreen calendar went.
enum CalendarWrite: Equatable, Sendable {
    /// Nothing was asked of the calendar yet, or it is off: the plan is in the app alone.
    case none
    /// The calendar matches the plan.
    case written
    /// The calendar couldn't be written. The plan is kept in the app, and the next write tries again.
    case failed
}
