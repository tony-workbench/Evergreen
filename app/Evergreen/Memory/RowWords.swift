import Foundation

/// A memory row in the app's own words for the person, built from the
/// row's data. A row whose data can't be read is said as its statement.
enum RowWords {
    /// "You usually run Sunday around 8 AM."
    static func sentence(_ row: MemoryRow) -> String {
        said(row) ?? row.statement
    }

    /// The row in the app's words; nil when its data can't be read.
    private static func said(_ row: MemoryRow) -> String? {
        switch row.kind {
        case "usual_slot": usualSlot(row)
        case "weekly_volume":
            number(row, "workoutsPerWeek").map {
                $0 < 1 ? String(localized: "You do less than one workout a week.") : String(localized: "You do about \(oneDecimal($0)) workouts a week.")
            }
        case "load": number(row, "ratioToUsual").map(loadWords)
        case "sleep": number(row, "hours7d").map { String(localized: "You’ve slept about \(oneDecimal($0)) hours a night this week.") }
        case "resting_hr": number(row, "bpm7d").map { String(localized: "Your resting heart rate is \(Int($0.rounded())) bpm this week.") }
        case "training_place": row.data["place"]?.string == "home" ? String(localized: "You train at home, without gym equipment.") : nil
        case "gear": number(row, "km").map { String(localized: "Your \(gearName(row)) have \(String(Int($0.rounded()))) km on them.") }
        case "mix":
            workoutsByActivity(row.statement) ?? VolumeWords.parts(row: row).flatMap { VolumeWords.sentence(perWeek: nil, parts: $0.parts, weeks: $0.weeks) }
        default: workoutsByActivity(row.statement)
        }
    }

    /// The gear by its own name; running shoes are what the app itself keeps under that name.
    private static func gearName(_ row: MemoryRow) -> String {
        guard let item = row.data["item"]?.string else { return String(localized: "gear") }
        return item == ShoeStatus.plainItem ? String(localized: "running shoes") : item
    }

    private static func number(_ row: MemoryRow, _ name: String) -> Double? { row.data[name]?.number }

    private static func oneDecimal(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) }

    private static func usualSlot(_ row: MemoryRow) -> String? {
        guard let slot = slot(row) else { return nil }
        let doing = verb(slot.activity, label: row.data["label"]?.string)
        return String(localized: "You usually \(doing) \(PlainWords.weekdayName(slot.weekday)) around \(PlainWords.clock(slot.hour)).")
    }

    /// A ratio as a percentage.
    private static let percentScale = 100.0
    /// Within this many percent of the usual, the week's training is "about your usual".
    private static let usualLoadPercent = 5

    private static func loadWords(_ ratio: Double) -> String {
        if ratio == 0 { return String(localized: "You haven’t trained this week yet.") }
        let percent = Int((abs(ratio - 1) * percentScale).rounded())
        return percent < usualLoadPercent
            ? String(localized: "This week’s training is about your usual.")
            : ratio > 1
                ? String(localized: "This week’s training is \(percent)% above your usual.")
                : String(localized: "This week’s training is \(percent)% below your usual.")
    }

    /// "Workouts by activity over the last 28 days: running 28, yoga 4." said as a person would.
    private static func workoutsByActivity(_ statement: String) -> String? {
        guard let found = statement.wholeMatch(of: /Workouts by activity over the last (\d+) days: (.+)\./),
            let days = Int(found.1)
        else { return nil }
        let parts = found.2.split(separator: ", ").compactMap(timesWords)
        guard !parts.isEmpty else { return nil }
        let week = ClockUnits.daysPerWeek
        let list = parts.joined(separator: ", ")
        return days % week == 0 ? String(localized: "Your last \(days / week) weeks: \(list).") : String(localized: "Your last \(days) days: \(list).")
    }

    /// "running 28" as "running 28 times"; nil for a part that doesn't end in a count.
    private static func timesWords(_ part: Substring) -> String? {
        guard let space = part.lastIndex(of: " "), let count = Int(part[part.index(after: space)...]) else { return nil }
        let name = part[..<space].lowercased() == "other" ? String(localized: "another kind") : String(part[..<space])
        return count == 1 ? String(localized: "\(name) once") : String(localized: "\(name) \(count) times")
    }

    /// A few words for "I won't use …": "Sunday 8 AM runs", "Sleep".
    static func title(_ row: MemoryRow) -> String {
        switch row.kind {
        case "usual_slot":
            guard let slot = slot(row) else { return String(localized: "that") }
            let name =
                slot.activity == .other ? (row.data["label"]?.string ?? String(localized: "workout")).lowercased() : slot.activity.displayName.lowercased()
            return String(localized: "\(PlainWords.weekdayName(slot.weekday)) \(PlainWords.clock(slot.hour)) \(name)s")
        case "weekly_volume": return String(localized: "your workouts per week")
        case "load": return String(localized: "your training load")
        case "sleep": return String(localized: "your sleep")
        case "resting_hr": return String(localized: "your resting heart rate")
        case "training_place": return String(localized: "training at home")
        case "gear": return String(localized: "your \(gearName(row))")
        default: return String(localized: "that")
        }
    }

    /// One muted line on where a row comes from: since when, and how often it was seen.
    static func support(_ row: MemoryRow) -> String {
        var parts: [String] = []
        let day = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        // How often it was seen says more than the day it was first written down, and the two read as a contradiction side by side.
        if row.kind == "training_place", let weeks = row.data["weeks"]?.number {
            parts.append(String(localized: "No elliptical or stair-climber workouts in the last \(Int(weeks)) weeks."))
        } else if let seen = row.data["weeksSeen"]?.number, let total = row.data["weeksTotal"]?.number {
            parts.append(String(localized: "Seen in \(Int(seen)) of the last \(Int(total)) weeks."))
        } else if let since = try? day.parse(row.since) {
            parts.append(String(localized: "Remembered since \(since.formatted(.dateTime.month(.wide).day()))."))
        }
        return parts.joined(separator: " ")
    }

    private static func slot(_ row: MemoryRow) -> (activity: ActivityKind, weekday: Int, hour: Int)? {
        guard let activity = row.data["activity"]?.string.flatMap(ActivityKind.init(rawValue:)),
            let weekday = row.data["weekday"]?.number.map(Int.init), PlainWords.weekdays.indices.contains(weekday),
            let hour = row.data["hour"]?.number.map(Int.init)
        else { return nil }
        return (activity, weekday, hour)
    }

    /// "run", "lift", "do yoga": what the person does, after "You usually".
    static func verb(_ activity: ActivityKind, label: String?) -> String {
        switch activity {
        case .run, .longRun: String(localized: "run", comment: "What the person does, after “You usually”")
        case .walk: String(localized: "walk", comment: "What the person does, after “You usually”")
        case .ride: String(localized: "ride", comment: "What the person does, after “You usually”")
        case .swim: String(localized: "swim", comment: "What the person does, after “You usually”")
        case .strength: String(localized: "lift", comment: "What the person does, after “You usually”")
        case .yoga: String(localized: "do yoga", comment: "What the person does, after “You usually”")
        case .stretch: String(localized: "stretch", comment: "What the person does, after “You usually”")
        case .elliptical: String(localized: "use the elliptical", comment: "What the person does, after “You usually”")
        case .rest: String(localized: "rest", comment: "What the person does, after “You usually”")
        case .other: label.map { String(localized: "do \($0.lowercased())") } ?? String(localized: "do a workout")
        }
    }
}
