import Foundation

/// How much the person trains, said once. Memory can hold the same fact three ways: workouts a week, workouts by
/// activity over four weeks, and each of the last weeks' counts. Running 28 times in 4 weeks is 7 workouts a week, so
/// "What I remember" says them as one sentence, and its Stop stops every line behind it.
enum VolumeWords {
    /// One activity and how many times it was done.
    struct Part: Equatable, Sendable {
        var name: String
        var count: Int
    }

    /// "You do about 7 workouts a week, all of them running." or, with more than one activity, "You do about 6.5
    /// workouts a week: in the last 4 weeks, 20 running, 4 strength training and 2 yoga." Without a weekly figure, the
    /// activities alone.
    static func sentence(perWeek: String?, parts: [Part], weeks: Int) -> String? {
        let span = weeks == 1 ? "the last week" : "the last \(weeks) weeks"
        guard let perWeek else {
            guard !parts.isEmpty else { return nil }
            // A lone "1 of another kind" needs its noun.
            if parts.count == 1, parts[0].name.hasPrefix("of ") {
                return "In \(span): \(parts[0].count) \(parts[0].count == 1 ? "workout" : "workouts") \(parts[0].name)."
            }
            return "In \(span): \(list(parts))."
        }
        // Under one a week is a count, not a rate: "about 0.2 workouts a week" is how no one talks.
        if let rate = Double(perWeek), rate < 1 {
            let count = parts.reduce(0) { $0 + $1.count }
            return count == 0 ? "You do less than one workout a week." : "You’ve done \(count) \(count == 1 ? "workout" : "workouts") in \(span)."
        }
        let total = "You do about \(perWeek) \(perWeek == "1" ? "workout" : "workouts") a week"
        switch parts.count {
        case 0: return "\(total)."
        case 1: return "\(total), all of them \(parts[0].name)."
        default: return "\(total): in \(span), \(list(parts))."
        }
    }

    /// "20 running, 4 strength training and 2 yoga"
    private static func list(_ parts: [Part]) -> String {
        let said = parts.map { "\($0.count) \($0.name)" }
        return said.count < 2 ? said.joined() : said.dropLast().joined(separator: ", ") + " and " + said[said.count - 1]
    }

    /// A row's "Workouts by activity over the last 28 days: running 28, yoga 4." as its parts and weeks.
    static func parts(rowStatement statement: String) -> (parts: [Part], weeks: Int)? {
        guard let found = statement.wholeMatch(of: /Workouts by activity over the last (\d+) days: (.+)\./),
              let days = Int(found.1) else { return nil }
        let parts = found.2.split(separator: ", ").compactMap(part)
        return parts.isEmpty ? nil : (parts, max(1, days / ClockUnits.daysPerWeek))
    }

    /// The mix row's parts: from its sentence when code wrote it, else from the counts behind it, whatever words an AI gave it.
    static func parts(row: MemoryRow) -> (parts: [Part], weeks: Int)? {
        if let said = parts(rowStatement: row.statement) { return said }
        guard row.kind == "mix", let counts = row.data["byActivity"]?.object else { return nil }
        let parts = counts.compactMap { name, count in
            count.number.map { Part(name: ActivityKind(rawValue: name).map(doing) ?? "of another kind", count: Int($0)) }
        }
        return parts.isEmpty ? nil : (parts.sorted { ($0.count, $1.name) > ($1.count, $0.name) }, mixWeeks)
    }

    /// The weeks a mix row counts over.
    private static let mixWeeks = 4

    private static func doing(_ activity: ActivityKind) -> String {
        switch activity {
        case .run, .longRun: "running"
        case .walk: "walking"
        case .strength: "strength training"
        case .ride: "cycling"
        case .swim: "swimming"
        case .other: "of another kind"
        default: activity.rawValue
        }
    }

    /// The brief's "Mix over 4 weeks: Running 20, Strength training 4, Yoga 2." as its parts.
    static func parts(briefText text: String) -> [Part]? {
        guard let found = text.wholeMatch(of: /Mix over 4 weeks: (.+)\./) else { return nil }
        let parts = found.1.split(separator: ", ").compactMap(part)
        return parts.isEmpty ? nil : parts
    }

    /// "running 28" or "Running 20" as a part named in lower case. The brief's last item, "3 in 2 other types", is
    /// kept too, so the sentence counts every workout: "3 of 2 other kinds" or "1 of another kind".
    private static func part(_ text: Substring) -> Part? {
        if let other = text.wholeMatch(of: /(\d+) in (\d+) other types?/), let count = Int(other.1), let kinds = Int(other.2) {
            return Part(name: kinds == 1 ? "of another kind" : "of \(kinds) other kinds", count: count)
        }
        guard let space = text.lastIndex(of: " "), let count = Int(text[text.index(after: space)...]) else { return nil }
        let name = text[..<space].lowercased()
        return Part(name: name == "other" ? "of another kind" : name, count: count)
    }

    /// "6.5" from the brief's "Workouts: 6.5 a week (4-week average)."
    static func perWeek(briefText text: String) -> String? {
        text.firstMatch(of: /Workouts: ([\d.]+) a week/).map { String($0.1) }
    }

    /// A number of workouts a week to one decimal, with no trailing ".0".
    static func perWeek(_ value: Double) -> String {
        // A fixed locale, so the sentence says "6.5" and never "6,5".
        value.formatted(.number.precision(.fractionLength(0...1)).locale(Locale(identifier: "en_US_POSIX")))
    }
}
