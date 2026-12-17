import Foundation

/// The words of the notifications the real triggers send. Same voice as the
/// rest: what happened and why, no guilt, nothing to buy.
extension NotificationCopy {
    /// Rain is likely during an outdoor workout.
    static func rain(_ ask: RainAsk, now: Date, calendar: Calendar = .current) -> (title: String, body: String) {
        let noun = Activity.noun(ask.session.slot)
        let start = ask.session.slot.start
        let title =
            if calendar.isDate(start, inSameDayAs: now) {
                String(localized: "Rain on today’s \(noun)")
            } else if calendar.date(byAdding: .day, value: 1, to: now).map({ calendar.isDate(start, inSameDayAs: $0) }) ?? false {
                String(localized: "Rain on tomorrow’s \(noun)")
            } else {
                String(localized: "Rain on \(start.formatted(.dateTime.weekday(.wide)))’s \(noun)")
            }
        let chance = String(localized: "\(ask.worstProbability)% chance of rain around \(start.clock).")
        let next =
            if let window = ask.dryWindow {
                String(localized: "It looks dry from \(window.start.clock). Want to move it?")
            } else if let place = ask.places.first {
                String(localized: "\(place.name) is \(place.distanceText) away if you’d rather go indoors.")
            } else {
                String(localized: "No dry gap that day, so it’s your call.")
            }
        return (title, "\(chance) \(next)")
    }

    /// The running shoes reached a threshold.
    static func shoes(_ status: ShoeStatus) -> (title: String, body: String)? {
        guard let event = status.event, let line = status.line else { return nil }
        return (event == .replace ? String(localized: "Time for new running shoes") : String(localized: "A heads-up about your running shoes"), line)
    }
}
