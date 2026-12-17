import Foundation

/// The person's current running shoes: when they started using them and,
/// if they said, what they are. The distance on them is never typed in; it is
/// the running distance Apple Health recorded since that day.
struct ShoeLog: Codable, Equatable, Sendable {
    static let storeKey = "shoes"
    /// A heads-up from here…
    static let headsUpKm = 480.0
    /// …and time to replace from here.
    static let replaceKm = 640.0

    var name: String?
    var startedOn: Date

    /// Kilometres run since the shoes were started: each run once, in its recorded distance.
    static func km(_ workouts: [Workout], since start: Date, until now: Date) -> Double {
        StandInAgent.mergeDuplicates(workouts.filter { $0.activityType == "Running" && $0.start >= start && $0.start <= now })
            .reduce(0) { $0 + ($1.distanceKm ?? 0) }
    }
}

/// What the distance on the shoes means.
enum ShoeEvent: String, Codable, Equatable, Sendable {
    case headsUp = "heads_up"
    case replace

    init?(km: Double) {
        if km >= ShoeLog.replaceKm { self = .replace } else if km >= ShoeLog.headsUpKm { self = .headsUp } else { return nil }
    }
}

/// The shoes and the distance on them now.
struct ShoeStatus: Equatable, Sendable {
    var log: ShoeLog
    var km: Double

    var event: ShoeEvent? { ShoeEvent(km: km) }

    /// What unnamed shoes are called to the engines and in prompts.
    static let plainItem = "running shoes"

    /// "running shoes", or their name.
    var item: String {
        let name = QuotedData.name(log.name ?? "")
        return name.isEmpty ? Self.plainItem : name
    }

    /// "Your running shoes", with their name when the person gave one.
    private var subject: String {
        item == Self.plainItem ? String(localized: "Your running shoes") : String(localized: "Your running shoes (\(item))")
    }

    /// Whole kilometres with no grouping, "1024".
    private var distance: String { String(Int(km.rounded())) }

    /// The one line the person reads; nil while the shoes are fine.
    var line: String? {
        switch event {
        case .headsUp: String(localized: "\(subject) have \(distance) km on them. Worth checking how the soles look.")
        case .replace: String(localized: "\(subject) have \(distance) km on them. Time for a new pair.")
        case nil: nil
        }
    }

    /// The shoes as the daily memory request takes them: `{ gear: [{ item, name?, startedOn, km }] }`. The engine takes
    /// only plain names and turns the whole request down for any other, so one it can't take is left out.
    func memoryExtras(calendar: Calendar = .current) -> JSONValue {
        var gear: [String: JSONValue] = [
            "item": .string(Self.plainItem), "startedOn": .string(RainCheck.day(log.startedOn, calendar)),
            "km": .number((km * 10).rounded() / 10),
        ]
        if let name = log.name, name.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9 _.'-]{0,39}/) != nil { gear["name"] = .string(name) }
        return ["gear": .array([.object(gear)])]
    }
}
