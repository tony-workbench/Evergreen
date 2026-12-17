import Foundation

/// The day letters under a week, as the week picture and the recent weeks draw them.
enum WeekStrip {
    nonisolated static let dayCount = 7

    /// "M T W T F S S" starting from a date's weekday.
    nonisolated static func letters(from start: Date, calendar: Calendar) -> [String] {
        (0..<dayCount).map { offset in
            let day = calendar.date(byAdding: .day, value: offset, to: start) ?? start
            return String(calendar.veryShortWeekdaySymbols[calendar.component(.weekday, from: day) - 1])
        }
    }
}
