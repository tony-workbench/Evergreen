import Foundation

/// A meeting on a workout, in the agent's words.
enum ClashWords {
    /// "A meeting lands on your run tomorrow. Move it to 7:45 AM?"
    static func headline(_ clash: MeetingClash, now: Date, calendar: Calendar = .current) -> String {
        let start = clash.slot.start
        let noun = Activity.noun(clash.slot)
        let what =
            if calendar.isDate(start, inSameDayAs: now) {
                String(localized: "A meeting lands on your \(noun) today.")
            } else if calendar.date(byAdding: .day, value: 1, to: now).map({ calendar.isDate(start, inSameDayAs: $0) }) ?? false {
                String(localized: "A meeting lands on your \(noun) tomorrow.")
            } else {
                String(localized: "A meeting lands on your \(noun) on \(start.formatted(.dateTime.weekday(.wide))).")
            }
        let question =
            if let to = clash.proposed {
                to.minutes < clash.slot.minutes
                    ? String(localized: "Move it to \(to.start.clock), \(to.minutes) minutes?") : String(localized: "Move it to \(to.start.clock)?")
            } else {
                String(localized: "No time near it is free. Keep it?")
            }
        return "\(what) \(question)"
    }

    /// "Your run is at 7:00 AM. The meeting is from 6:45 AM to 7:45 AM."
    static func detail(_ clash: MeetingClash) -> String {
        let run = String(localized: "Your \(Activity.noun(clash.slot)) is at \(clash.slot.start.clock).")
        let meeting =
            clash.meetings.count == 1
            ? clash.meetings.first.map { String(localized: "The meeting is from \($0.start.clock) to \($0.end.clock).") }
            : String(localized: "\(clash.meetings.count) meetings overlap it.")
        return [run, meeting].compactMap(\.self).joined(separator: " ")
    }
}
