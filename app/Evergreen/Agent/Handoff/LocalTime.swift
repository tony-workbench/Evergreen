import Foundation

/// A moment as the agents write it: `YYYY-MM-DDTHH:MM:SS`, an optional
/// fraction of at most three digits, then `+HH:MM` or `-HH:MM`. `Z` is not accepted, because the
/// local day and hour are read straight from the text.
struct LocalTime: Codable, Equatable, Hashable, Sendable {
    let text: String

    /// "YYYY-MM-DD" and "HH:MM", as long as they are in the text.
    static let dayLength = 10
    private static let clockLength = 5

    init?(_ text: String) {
        guard
            text.wholeMatch(of: /\d{4}-(?:0[1-9]|1[0-2])-(?:0[1-9]|[12]\d|3[01])T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d{1,3})?[+-](?:[01]\d|2[0-3]):[0-5]\d/)
                != nil
        else { return nil }
        self.text = text
    }

    /// A local day (`YYYY-MM-DD`) and time (`HH:MM`) at an offset from UTC.
    init?(day: String, time: String, offsetMinutes: Int) {
        let sign = offsetMinutes < 0 ? "-" : "+"
        let offset = String(format: "%02d:%02d", abs(offsetMinutes) / ClockUnits.minutesPerHour, abs(offsetMinutes) % ClockUnits.minutesPerHour)
        self.init("\(day)T\(time):00\(sign)\(offset)")
    }

    /// A moment as it reads on the clock in a time zone.
    init(_ date: Date, in zone: TimeZone) {
        let format = ISO8601DateFormatter()
        format.timeZone = zone
        format.formatOptions = [.withInternetDateTime]
        let text = format.string(from: date)
        // The formatter writes UTC as "Z"; the agents want the offset spelled out.
        self.text = text.hasSuffix("Z") ? String(text.dropLast()) + "+00:00" : text
    }

    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let time = LocalTime(text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a time with an offset"))
        }
        self = time
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }

    /// The local day, `YYYY-MM-DD`.
    var day: String { String(text.prefix(Self.dayLength)) }
    /// The local time, `HH:MM`.
    var clock: String { String(text.dropFirst(Self.dayLength + 1).prefix(Self.clockLength)) }

    /// Calendar.date(from:) can silently roll invalid dates and skipped DST hours forward.
    /// Only accept the wall clock the person or the planner actually specified.
    static func wallDate(day: String, clock: String, calendar: Calendar) -> Date? {
        guard let d = day.wholeMatch(of: /([0-9]{4})-([0-9]{2})-([0-9]{2})/),
            let t = clock.wholeMatch(of: /([0-9]{2}):([0-9]{2})/),
            let year = Int(d.1), year > 0, let month = Int(d.2), let date = Int(d.3),
            let hour = Int(t.1), let minute = Int(t.2)
        else { return nil }
        let parts = DateComponents(year: year, month: month, day: date, hour: hour, minute: minute)
        guard let value = calendar.date(from: parts), calendar.date(value, matchesComponents: parts) else { return nil }
        return value
    }

    /// The moment itself.
    var date: Date? {
        let whole = ISO8601DateFormatter()
        let fraction = ISO8601DateFormatter()
        fraction.formatOptions.insert(.withFractionalSeconds)
        return whole.date(from: text) ?? fraction.date(from: text)
    }
}
