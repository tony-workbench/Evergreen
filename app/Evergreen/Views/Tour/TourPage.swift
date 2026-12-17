import Foundation

/// The tour's pages in order: what each says, the sky it is under and how the buddy reacts.
enum TourPage: Int, CaseIterable {
    case plan, meeting, rain, notNow

    var title: String {
        switch self {
        case .plan: "I plan your workouts around your week."
        case .meeting: "A meeting lands on your run? I move it."
        case .rain: "Rain on the way?\nI ask you first."
        case .notNow: "Not a good time? Tap “Not now”."
        }
    }

    var line: String {
        switch self {
        case .plan: "I check your calendar and Apple Health first."
        case .meeting: "You don’t have to do anything, and you can undo it."
        case .rain: "Move to a dry hour, go indoors, or keep your time."
        case .notNow: "I stop planning around that time and find you another."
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
