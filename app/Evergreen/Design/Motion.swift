import Foundation

/// Whether the screens move: not with the system's Reduce Motion on, nor on a debug UI-test launch with `-reduceMotion`
/// (Views/Debug/UITestArguments.swift). Every view that reads `accessibilityReduceMotion` asks this with it.
@MainActor
enum Motion {
    /// How often the buddy is drawn while it moves.
    static let framesPerSecond = 30.0

    // The tour's examples, which share a pace
    /// How long an example stands still before it plays, so its first picture is read.
    static let exampleStartSeconds = 1.2
    /// One thing in an example that comes, goes or changes.
    static let exampleChangeSeconds = 0.35
    /// The rest after something has landed, before what comes next.
    static let exampleRestSeconds = 0.5

    /// True when movement should be left out: Reduce Motion is on, or a UI test asked for it.
    static func reduced(_ system: Bool) -> Bool {
        system || forcedReduced
    }

    /// Whether the buddy breathes while it rests. Not on a UI-test launch either: a test waits for the screen to be still.
    static func breathes(_ system: Bool) -> Bool {
        #if DEBUG
            if UITestArguments.isSeeded() { return false }
        #endif
        return !reduced(system)
    }

    private static var forcedReduced: Bool {
        #if DEBUG
            return UITestArguments.reducesMotion()
        #else
            return false
        #endif
    }
}
