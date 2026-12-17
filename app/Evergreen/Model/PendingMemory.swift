import Foundation

/// A change to what is remembered that the person asked for in words. It
/// is never carried out by the model, or straight from a sentence: it waits
/// on Today as a card, and only the person's tap on Confirm does it.
enum PendingMemory: Equatable, Sendable {
    /// Stop using these remembered lines (they can be restored).
    case stop(keys: [String], title: String)
    /// Use a stopped line again.
    case restore(key: String, title: String)
    /// Forget one day, YYYY-MM-DD.
    case forgetDay(String)
    case forgetEverything
    /// The sentence asked to forget, but not clearly what: the person chooses, and then confirms.
    case forgetWhich

    /// The question on the card.
    var question: String {
        switch self {
        case .stop(_, let title): String(localized: "Stop planning around \(title)?")
        case .restore(_, let title): String(localized: "Use \(title) again?")
        case .forgetDay(let day): String(localized: "Forget \(MemoryForgetControls.fullDayTitle(day))?")
        case .forgetEverything: String(localized: "Forget everything I remember?")
        case .forgetWhich: String(localized: "Forget one day, or everything?")
        }
    }

    /// What it means, in one line.
    var detail: String {
        switch self {
        case .stop: String(localized: "I won’t use it until you restore it in What I remember.")
        case .restore: String(localized: "I’ll plan around it again, as before you stopped it.")
        case .forgetDay(let day):
            String(localized: "What I worked out from \(MemoryForgetControls.fullDayTitle(day)) is deleted, and that day alone. It is left out from now on.")
        case .forgetEverything:
            String(
                localized:
                    "Everything I worked out about your routine and your body is deleted, with your workout records (sets and weights), past plans and shoe record. This can’t be undone. Your workouts in Apple Health stay."
            )
        case .forgetWhich: String(localized: "Nothing is forgotten yet. Choose, and I’ll ask once more before deleting anything.")
        }
    }

    var confirm: String {
        switch self {
        case .stop: String(localized: "Stop")
        case .restore: String(localized: "Use again")
        case .forgetDay, .forgetEverything, .forgetWhich: String(localized: "Forget")
        }
    }

    /// What is said once it is done, on the memory agent's card.
    var done: String {
        switch self {
        case .stop(_, let title): String(localized: "Done. I won’t plan around \(title).")
        case .restore(_, let title): String(localized: "Done. I’m using \(title) again.")
        case .forgetDay(let day): String(localized: "Done. I forgot \(MemoryForgetControls.fullDayTitle(day)).")
        case .forgetEverything: String(localized: "Done. I forgot everything I had worked out about you.")
        case .forgetWhich: ""
        }
    }

    /// The line for the list of what the app did, written only once it is done.
    @MainActor var logLine: String {
        switch self {
        case .stop(_, let title): "Stopped planning around \(title)"
        case .restore(_, let title): "Using \(title) again"
        case .forgetDay(let day): "Forgot \(MemoryForgetControls.dayTitle(day))"
        case .forgetEverything: "Forgot everything"
        case .forgetWhich: ""
        }
    }

    /// What is said when it couldn't be done, whichever it was.
    static let failed = String(localized: "That didn’t work just now. Open What I remember to see how it stands, and try again there.")
}
