import Foundation

/// The things Evergreen does by itself, each of which the person can turn off in Settings. All are on until turned off,
/// except "Always ask me to pick one time", which is off until turned on.
enum Automatic: String, CaseIterable, Identifiable, Sendable {
    case memory = "auto_memory"
    case week = "auto_week"
    case rain = "auto_rain"
    case shoes = "auto_shoes"
    /// Whether a clash is asked about. An earlier build moved workouts by itself under this key: on or untouched there means
    /// being asked now, and off stays off, so no old value makes anything move.
    case meetings = "auto_meetings"
    case keepReminding = "auto_keep_reminding"
    case pickEachDay = "auto_pick_each_day"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .memory: String(localized: "Daily memory update")
        case .week: String(localized: "Weekly suggestions")
        case .rain: String(localized: "Rain check")
        case .shoes: String(localized: "Shoe mileage check")
        case .meetings: String(localized: "Ask me when a meeting lands on a workout")
        case .keepReminding: String(localized: "Keep reminding me until I’ve trained")
        case .pickEachDay: String(localized: "Always ask me to pick one time")
        }
    }

    /// One line on what it does and what it costs.
    var hint: String {
        switch self {
        case .memory: String(localized: "One AI call a day.")
        case .week: String(localized: "One AI call when the day, what I remember or your calendar changes.")
        case .rain: String(localized: "For outdoor workouts in the next two days. No AI.")
        case .shoes: String(localized: "From your runs in Apple Health. Once a pair is worn out, the AI searches the web for new ones.")
        case .meetings: String(localized: "I suggest the nearest free time. Nothing moves until you say yes. No AI.")
        case .keepReminding: String(localized: "At each of the day’s times, up to six a day, none from 22:00 to 09:00 or your earlier start. No AI.")
        case .pickEachDay: String(localized: "Only the time you pick reminds, or the first one until you pick. Nothing moves by itself. No AI.")
        }
    }

    /// What it is before the person touches it.
    var startsOn: Bool { self != .pickEachDay }

    func isOn(_ defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: rawValue) as? Bool ?? startsOn
    }

    /// Whether changing it changes the reminders of the days at home.
    var changesReminders: Bool { self == .keepReminding || self == .pickEachDay }
}
