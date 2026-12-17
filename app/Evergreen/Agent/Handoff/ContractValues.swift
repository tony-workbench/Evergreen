import Foundation

/// The closed lists of the hand-off shapes (contract/schemas): a word that isn't on its list is refused when the value is
/// read, so nothing later has to wonder what it means. The fields themselves stay text.
enum ContractValues {
    enum Intensity: String, CaseIterable { case easy, steady, hard }
    enum BlockStatus: String, CaseIterable { case new, moved, resized, cancelled }
    enum IntentKind: String, CaseIterable { case add, move, resize, cancel, race }
    enum PartOfDay: String, CaseIterable { case morning, afternoon, evening }
    enum ResultKind: String, CaseIterable { case add, move, resize, cancel, race, question, none }
    enum RowGroup: String, CaseIterable { case routine, body, load, response, gear, goal }
    enum RowKind: String, CaseIterable {
        case usualSlot = "usual_slot", weeklyVolume = "weekly_volume", load, sleep, restingHR = "resting_hr", mix, response, gear, goal
        case trainingPlace = "training_place"
    }
    enum RowState: String, CaseIterable {
        case candidate, saved, confirmed, rejected, superseded, inactive
        /// The app's own, for a row that waits for "Is this right?"; no engine sends or takes it.
        case review
    }

    static let focuses: Set<String> = ["full", "lower", "upper", "full_lower", "full_upper"]

    static let sessionMinutes = 0...240
    static let intentMinutes = 5...240
    static let blockMinutes = 0...1440
    static let longestTitle = 60
    /// Six days can be ruled out; seven is the whole week.
    static let ruledOutDays = 1...6
    static let mostAnswers = 3
    static let raceKm = 0.0...100.0
    /// Kilograms a backpack holds.
    static let backpackKg = 1.0...12.0
    /// Fewer weeks than this without a gym don't make "trains at home" a memory.
    static let homeWeeks = 8.0

    static func isDay(_ text: String) -> Bool { text.wholeMatch(of: /\d{4}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01])/) != nil }
    static func isMovementId(_ text: String) -> Bool { text.wholeMatch(of: /[a-z0-9_]{1,48}/) != nil }

    /// Whether a memory row's data is what its kind holds, for the two kinds the plan and the calendar read number by number.
    static func fits(_ data: JSONValue, kind: String) -> Bool {
        func whole(_ field: String, _ range: ClosedRange<Double>) -> Bool {
            data[field]?.number.map { range.contains($0) && $0 == $0.rounded() } ?? false
        }
        let isSlot = data["weekday"] != nil
        switch RowKind(rawValue: kind) {
        case .usualSlot:
            return data["activity"]?.string.flatMap(ActivityKind.init(rawValue:)) != nil && whole("weekday", 0...6) && whole("hour", 0...23)
                && whole("minutes", Double(intentMinutes.lowerBound)...Double(intentMinutes.upperBound))
        case .trainingPlace:
            return data["place"]?.string == "home" && data["gymWorkouts"]?.number == 0 && (data["weeks"]?.number ?? 0) >= homeWeeks
        default:
            // A usual time's weekday belongs to no other kind.
            return !isSlot
        }
    }

    static func isClock(_ text: String) -> Bool { text.wholeMatch(of: /(?:[01]\d|2[0-3]):[0-5]\d/) != nil }
}

/// An id with a type of its own, so one kind can't be passed where another is meant. It is written and read as plain text;
/// code goes from one kind to another only by saying so, through `text`.
protocol TextID: Codable, Hashable, Comparable, Sendable, ExpressibleByStringInterpolation, CustomStringConvertible {
    var text: String { get }
    init(_ text: String)
}

/// One memory row.
struct MemoryID: TextID {
    let text: String
    init(_ text: String) { self.text = text }
}

/// One session of a proposed week, also once it is confirmed and looked back on.
struct SessionID: TextID {
    let text: String
    init(_ text: String) { self.text = text }
}

/// One workout on the plan.
struct PlanEntryID: TextID {
    let text: String
    init(_ text: String) { self.text = text }
}

/// One movement of the library.
struct MovementID: TextID {
    let text: String
    init(_ text: String) { self.text = text }
}

/// One change to the plan, the same each time it is sent, so it is recorded once and undone once.
struct OperationID: TextID {
    let text: String
    init(_ text: String) { self.text = text }
}

extension TextID {
    init(stringLiteral value: String) { self.init(value) }

    init(from decoder: Decoder) throws { self.init(try decoder.singleValueContainer().decode(String.self)) }

    static func < (one: Self, other: Self) -> Bool { one.text < other.text }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }

    var description: String { text }
}

extension KeyedDecodingContainer {
    /// The value when it is allowed; the error names the field and never repeats what was in it.
    func checked<T: Decodable>(_ key: Key, _ rule: String, _ allows: (T) -> Bool) throws -> T {
        let value = try decode(T.self, forKey: key)
        guard allows(value) else { throw refusal(key, rule) }
        return value
    }

    /// The same for a field that may be left out.
    func checkedIfPresent<T: Decodable>(_ key: Key, _ rule: String, _ allows: (T) -> Bool) throws -> T? {
        guard let value = try decodeIfPresent(T.self, forKey: key) else { return nil }
        guard allows(value) else { throw refusal(key, rule) }
        return value
    }

    /// A word from a closed list.
    func word<List: RawRepresentable<String>>(_ key: Key, from list: List.Type) throws -> String {
        try checked(key, "not on the list") { list.init(rawValue: $0) != nil }
    }

    /// Refuses a value with a field the shape doesn't have. For the shapes a model or a person's file fills in: from an
    /// engine, a field added later is only left out.
    static func refuseOthers(in decoder: Decoder) throws {
        let all = try decoder.container(keyedBy: AnyField.self).allKeys
        if let other = all.first(where: { Key(stringValue: $0.stringValue) == nil }) {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath + [other], debugDescription: "not a field of this shape"))
        }
    }

    func refusal(_ key: Key, _ rule: String) -> DecodingError {
        .dataCorruptedError(forKey: key, in: self, debugDescription: rule)
    }
}

private struct AnyField: CodingKey {
    var stringValue: String
    var intValue: Int? { nil }
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}
