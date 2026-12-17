import SwiftUI

/// Words for an action on the plan: what was done, the time before and
/// after, and why.
enum ActionCopy {
    static func headline(_ action: AgentAction) -> String {
        switch action.kind {
        case .move: String(localized: "Saved your workout")
        case .shrink: String(localized: "Made it fit")
        case .note: action.title ?? String(localized: "Noted")
        case .addWorkout: action.title ?? String(localized: "Added a workout")
        }
    }

    /// "12:00 PM, 30 min → 6:30 PM, 15 min", old value struck through.
    static func beforeAfter(_ action: AgentAction) -> Text? {
        switch (action.before, action.after) {
        case (let before?, let after?):
            Text("\(Text(before.summary).strikethrough().foregroundStyle(Theme.textMuted)) → \(Text(after.summary).fontWeight(.semibold))")
        case (nil, let after?):
            Text(after.summary).fontWeight(.semibold)
        default:
            nil
        }
    }

    /// From this hour on, today is "tonight".
    private static let tonightHour = 17

    static func when(_ date: Date, now: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDate(date, inSameDayAs: now) {
            return calendar.component(.hour, from: date) >= tonightHour ? String(localized: "tonight") : String(localized: "today")
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: tomorrow) {
            return String(localized: "tomorrow")
        }
        return date.formatted(.dateTime.weekday(.wide))
    }

    /// VoiceOver reads each action as one sentence.
    static func spoken(_ action: AgentAction) -> String {
        guard let after = action.after else { return "\(headline(action)). \(action.reason)" }
        return String(localized: "\(headline(action)), \(after.start.clock), \(after.minutes) minutes. \(action.reason)")
    }
}

// MARK: Moves

extension ActionCopy {
    /// "Thu 12:15 PM → Fri 12:15 PM", old time struck through; a shrink adds
    /// the new length.
    static func moveChange(_ action: AgentAction) -> Text? {
        guard let before = action.before, let after = action.after else { return nil }
        let old = dayClock(before.start)
        var new = dayClock(after.start)
        if after.minutes != before.minutes { new = String(localized: "\(new), \(after.minutes) min") }
        return Text("\(Text(old).strikethrough().foregroundStyle(Theme.textMuted)) → \(Text(new).fontWeight(.semibold))")
    }

    /// "A new meeting overlaps your Thursday workout." for a move the person said
    /// yes to; the action's own reason otherwise.
    static func moveReason(_ action: AgentAction) -> String {
        guard action.isOffAMeeting, let before = action.before else { return action.reason }
        let day = before.start.formatted(.dateTime.weekday(.wide))
        guard let after = action.after else { return String(localized: "A meeting landed on your \(day) workout.") }
        return String(localized: "A meeting landed on your \(day) workout. \(after.start.clock) is your next open time.")
    }

    /// "Still three this week. You’re on track.", with the new place when there is one.
    static func moveKeep(_ action: AgentAction, countWord: String) -> String {
        [String(localized: "Still \(countWord) this week. You’re on track."), action.after?.place].compactMap { $0 }.joined(separator: " · ")
    }

    /// "Thu 12:15 PM"
    static func dayClock(_ date: Date) -> String {
        "\(date.formatted(.dateTime.weekday(.abbreviated))) \(date.clock)"
    }
}
