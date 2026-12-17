import Foundation

/// A rain ask in the agent's words.
enum RainWords {
    /// Keeps "2 PM" on one line.
    private static let noBreakSpace = "\u{A0}"

    /// "Rain at 8:30 tomorrow. Move to 2 PM, or go indoors?"
    static func headline(_ ask: RainAsk, now: Date, calendar: Calendar = .current) -> String {
        let start = ask.session.slot.start
        let hour = Basis.bareHour(start, calendar)
        let rain =
            if calendar.isDate(start, inSameDayAs: now) {
                String(localized: "Rain at \(hour) today.")
            } else if calendar.date(byAdding: .day, value: 1, to: now).map({ calendar.isDate(start, inSameDayAs: $0) }) ?? false {
                String(localized: "Rain at \(hour) tomorrow.")
            } else {
                String(localized: "Rain at \(hour) on \(start.formatted(.dateTime.weekday(.wide))).")
            }
        let dry = ask.dryWindow.map { Basis.hour($0.start, calendar).replacing(" ", with: noBreakSpace) }
        let choice =
            switch (dry, ask.places.isEmpty) {
            case (let dry?, false): String(localized: "Move to \(dry), or go indoors?")
            case (let dry?, true): String(localized: "Move to \(dry)?")
            case (nil, false): String(localized: "Go indoors, or keep it?")
            case (nil, true): String(localized: "No dry gap that day. Keep it?")
            }
        return "\(rain) \(choice)"
    }

    /// "70% chance of rain during your run."
    static func detail(_ ask: RainAsk) -> String {
        String(localized: "\(ask.worstProbability)% chance of rain during your \(Activity.noun(ask.session.slot)).")
    }
}
