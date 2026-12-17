import SwiftUI

/// A day's events on the person's own calendars, as grey bars at their hours: when they are, never what they are.
struct WeekBusyStrip: View {
    /// From and to, as shares of the hours drawn.
    let spans: [ClosedRange<Double>]

    /// The strip's height, and the least a short event is drawn with, so it can be seen.
    static let height: CGFloat = 32
    private static let leastHeight: CGFloat = 3
    /// The hours drawn, 7:00 to 22:00. What lies outside them isn't drawn.
    private static let hours = 7.0...22.0

    var body: some View {
        ZStack(alignment: .top) {
            Color.clear
            ForEach(Array(spans.enumerated()), id: \.offset) { _, span in
                RoundedRectangle(cornerRadius: Theme.radiusMark, style: .continuous)
                    .fill(Theme.rule)
                    .frame(height: max(Self.leastHeight, (span.upperBound - span.lowerBound) * Self.height - Theme.borderWidth))
                    .offset(y: span.lowerBound * Self.height)
            }
        }
        .frame(height: Self.height)
        .clipped()
    }

    /// The part of each event that falls on `day`, within the hours drawn.
    static func spans(_ busy: [Busy], on day: Date, calendar: Calendar) -> [ClosedRange<Double>] {
        guard let from = calendar.date(bySettingHour: Int(hours.lowerBound), minute: 0, second: 0, of: day),
            let to = calendar.date(bySettingHour: Int(hours.upperBound), minute: 0, second: 0, of: day)
        else { return [] }
        let length = to.timeIntervalSince(from)
        return busy.compactMap { event in
            let start = max(event.start, from)
            let end = min(event.end, to)
            guard end > start else { return nil }
            return start.timeIntervalSince(from) / length...end.timeIntervalSince(from) / length
        }
    }
}
