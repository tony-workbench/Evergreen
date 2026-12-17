import Foundation

/// The tour's pages in order: what each says, the sky it is under and how the buddy reacts.
enum TourPage: Int, CaseIterable {
    case plan, meeting, rain, notNow

    var title: String {
        switch self {
        case .plan: String(localized: "I plan your workouts around your week.")
        case .meeting: String(localized: "Meeting on your run? I suggest another time.")
        case .rain: String(localized: "Rain on the way?\nI ask you first.")
        case .notNow: String(localized: "Not a good time? Tap “Not now”.")
        }
    }

    var line: String {
        switch self {
        case .plan: String(localized: "I check your calendar and Apple Health first.")
        case .meeting: String(localized: "I find the nearest free time. Nothing moves until you say yes.")
        case .rain: String(localized: "Move to a dry hour, go indoors, or keep your time.")
        case .notNow: String(localized: "I stop planning around that time and find you another.")
        }
    }

    var sky: Sky {
        switch self {
        case .plan: .morning
        case .meeting: .evening
        case .rain: .rain
        case .notNow: .noon
        }
    }

    /// The buddy's reaction once the example has played.
    var move: TourBuddy.Move {
        switch self {
        case .plan: .wave
        case .meeting, .rain: .hop
        case .notNow: .celebrate
        }
    }

    var next: TourPage? { TourPage(rawValue: rawValue + 1) }
    var previous: TourPage? { TourPage(rawValue: rawValue - 1) }
}
