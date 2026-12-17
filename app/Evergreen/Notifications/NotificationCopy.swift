import Foundation

/// Every notification's words, in one place. Same voice as the app: an encouraging coach that
/// says why, never guilt, streaks or points.
enum NotificationCopy {
    /// 30 minutes before a planned workout.
    static func reminder(_ item: PlanItem) -> (title: String, body: String) {
        (
            String(localized: "\(Activity.title(item.slot)) at \(item.slot.start.clock)"),
            String(localized: "\(item.slot.minutes) minutes. You planned it, now go get it!")
        )
    }

    /// A meeting landed on a workout. It shows on the lock screen, so it never names the meeting, nor says when it is.
    static func clash(_ clash: MeetingClash) -> (title: String, body: String) {
        let noun = Activity.noun(clash.slot)
        let clock = clash.slot.start.clock
        let body =
            if let to = clash.proposed {
                to.minutes < clash.slot.minutes
                    ? String(localized: "A meeting overlaps your \(clock) \(noun). Move it to \(to.start.clock), \(to.minutes) minutes?")
                    : String(localized: "A meeting overlaps your \(clock) \(noun). Move it to \(to.start.clock)?")
            } else {
                String(localized: "A meeting overlaps your \(clock) \(noun), and no time near it is free. Keep it, or pick another time in the app.")
            }
        return (String(localized: "A meeting landed on your \(noun)"), body)
    }

    /// Sunday evening, for the person who plans by their rules.
    static let weekAhead = (
        title: String(localized: "Your week ahead"), body: String(localized: "Open Evergreen to see which days are at home and what each one holds.")
    )

    // MARK: A day at home (see WorkoutReminders)

    /// 21:00 the evening before.
    static func homeTomorrow(_ session: WorkoutReminders.Session, at start: Date) -> (title: String, body: String) {
        (
            String(localized: "Tomorrow at home"),
            String(localized: "\(session.focusWords.capitalizedFirst) at \(start.clock), about \(session.minutes) minutes.")
        )
    }

    /// 21:00 the evening before a day out.
    static let outTomorrow = (
        title: String(localized: "Tomorrow you’re out"), body: String(localized: "No workout tomorrow. If you’ll be home after all, tap “I’m home tomorrow”.")
    )

    /// 21:00 the evening before, with "Always ask me to pick one time" on and no time picked yet.
    static func homePickTomorrow(_ session: WorkoutReminders.Session, times: [Date]) -> (title: String, body: String) {
        let clocks = times.map(\.clock)
        let list = clocks.count > 1 ? String(localized: "\(clocks.dropLast().joined(separator: ", ")) or \(clocks.last ?? "")") : (clocks.first ?? "")
        return (
            String(localized: "Tomorrow at home: pick a time"),
            String(localized: "\(session.focusWords.capitalizedFirst), about \(session.minutes) minutes, at \(list). Only the time you pick reminds you.")
        )
    }

    /// Ten minutes before.
    static func homeSoon(_ session: WorkoutReminders.Session) -> (title: String, body: String) {
        (String(localized: "In 10 minutes"), String(localized: "\(session.movements) movements, about \(session.minutes) minutes."))
    }

    /// At the time, at each later time, and the last time of the day.
    static func homeNow(_ session: WorkoutReminders.Session, last: Bool, at start: Date) -> (title: String, body: String) {
        last
            ? (
                String(localized: "Last time today"),
                String(localized: "\(session.focusWords.capitalizedFirst) at \(start.clock). Start now, or skip today and pick it up next time.")
            )
            : (
                String(localized: "Time for your workout"),
                String(localized: "\(session.focusWords.capitalizedFirst), about \(session.minutes) minutes. Start when you’re ready.")
            )
    }

    /// Twenty minutes after the time with nothing started: the later time it now waits for.
    static func homeMoved(to next: Date) -> (title: String, body: String) {
        (String(localized: "Moved to \(next.clock)"), String(localized: "No rush. Your workout waits for \(next.clock), or start now if you have the time."))
    }

    /// Twenty minutes after a picked time with nothing started: asked once, nothing moves by itself.
    static func homeAsk(next: Date) -> (title: String, body: String) {
        (
            String(localized: "Move to later today?"),
            String(localized: "Not started yet. Move today’s workout to \(next.clock), or start now if you have the time.")
        )
    }

    /// Rain all afternoon on a day at home.
    static func rainSnacks(count: Int, minutes: Int) -> (title: String, body: String) {
        (
            String(localized: "Rain this afternoon"),
            String(localized: "\(count) short breaks of \(minutes) minutes could stand in for a walk. Open Evergreen to add them.")
        )
    }
}

extension String {
    fileprivate var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
