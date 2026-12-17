/// How "Confirm" on a preview, or "Add" on a suggestion, ended.
enum PlacementOutcome: Equatable, Sendable {
    /// On the plan, and on the calendar when it is on.
    case written
    /// Something else is there now: nothing was written, and a new preview is up.
    case timeTaken
    /// The time is over: nothing was written.
    case timePassed
    /// Nothing was written; trying again can help.
    case failed
    /// On the plan, but the calendar or the phone's store couldn't be written.
    case partlyWritten
    /// The preview was closed before it was written: nothing to say.
    case dismissed
    /// Another preview came up before this one was written: nothing was written, and the new one waits.
    case replaced

    /// Whether the workout is on the plan now.
    var isOnPlan: Bool { self == .written || self == .partlyWritten }

    /// The line the person reads; nil when all went well.
    var words: String? {
        switch self {
        case .written, .dismissed: nil
        case .timeTaken: String(localized: "That time was just taken, so nothing was added. Here’s another look.")
        case .timePassed: String(localized: "That time has passed, so nothing was added. Pick a later one.")
        case .failed: String(localized: "That didn’t save. Try again.")
        case .partlyWritten: String(localized: "It’s on your plan, but it isn’t fully saved yet. I’ll try again.")
        case .replaced: String(localized: "The preview changed just now, so nothing was added. Look at this one first.")
        }
    }
}
