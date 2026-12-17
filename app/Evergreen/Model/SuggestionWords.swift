import Foundation

/// A suggestion as sentences, never as a dotted string of labels.
enum SuggestionWords {
    /// "Run, Monday at 7 AM." The one large statement on Today. The weekday is read in `calendar`, like the week picture.
    static func statement(_ session: WeekPlan.Session, calendar: Calendar = .current) -> String {
        guard let slot = session.after else { return session.title }
        return "\(Activity.title(slot)), \(weekday(slot.start, calendar)) \(at(slot.start, calendar))."
    }

    /// "40 minutes, as usual." or "27 minutes. Kept short so this week stays close to your normal."
    /// A reason that only repeats the statement ("Your usual Monday 7 AM run.") is said as "as usual".
    static func detail(_ session: WeekPlan.Session) -> String {
        guard let slot = session.after else { return PlainWords.reason(session.reason) }
        let minutes =
            PlainWords.opensWithUsual(session.reason)
            ? String(localized: "\(slot.minutes) minutes, as usual.")
            : String(localized: "\(slot.minutes) minutes.")
        return [minutes, rest(of: session.reason)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// The reason in plain words, without its first sentence when that only says the usual time.
    private static func rest(of reason: String) -> String {
        let usual = PlainWords.opensWithUsual(reason)
        if usual, let rest = PlainWords.afterFirst(reason) { return rest }
        let sentences = PlainWords.reason(reason).split(separator: ". ", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: ". ")) }
        return (usual ? Array(sentences.dropFirst()) : sentences).filter { !$0.isEmpty }.map { $0 + "." }.joined(separator: " ")
    }

    /// "at 7 AM", "at 7:30 AM", "at noon", "at 6 PM": always with AM or PM, like the plan's rows.
    static func at(_ date: Date, _ calendar: Calendar = .current) -> String {
        String(localized: "at \(time(date, calendar))")
    }

    /// "7 AM", "7:30 AM", "noon", "6 PM".
    static func time(_ date: Date, _ calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return parts.hour == 12 && parts.minute == 0 ? String(localized: "noon") : Basis.hour(date, calendar)
    }

    /// "Monday", read in `calendar` and its time zone.
    static func weekday(_ date: Date, _ calendar: Calendar = .current) -> String {
        var style = Date.FormatStyle.dateTime.weekday(.wide)
        style.calendar = calendar
        style.timeZone = calendar.timeZone
        return date.formatted(style)
    }

    /// The headline kept for VoiceOver and the Why sheet: the statement and its detail.
    static func headline(_ session: WeekPlan.Session, calendar: Calendar = .current) -> String {
        "\(statement(session, calendar: calendar)) \(detail(session))"
    }
}
