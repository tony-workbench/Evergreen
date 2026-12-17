import SwiftUI

/// The last 4 weeks as rows of dots: a full dot for a day with a workout, a
/// small one for a day without, and green on the person's usual days.
/// The dots draw in column by column; all at once under Reduce Motion. A
/// one-line legend says what they are.
struct RecentWeeksGrid: View {
    let weeks: RecentWeeks

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    /// Reduce Motion, or a UI test's `-reduceMotion` (Design/Motion.swift).
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }
    @State private var shown = false

    /// A day with a workout, and one without.
    private static let fullDot: CGFloat = 12
    private static let emptyDot: CGFloat = 6
    /// How small a dot is before it draws in, as a share of its size.
    private static let hiddenScale: CGFloat = 0.4
    /// How much later each column starts than the one before, and each row, in seconds.
    private static let columnDelay = 0.09
    private static let rowDelay = 0.02

    var body: some View {
        VStack(spacing: Theme.sm) {
            ForEach(Array(weeks.weeks.enumerated()), id: \.offset) { row, days in
                HStack(spacing: 0) {
                    ForEach(Array(days.enumerated()), id: \.offset) { column, active in
                        Circle()
                            .fill(active ? (weeks.usualColumns.contains(column) ? Theme.success : Theme.text) : Theme.rule)
                            .frame(width: active ? Self.fullDot : Self.emptyDot, height: active ? Self.fullDot : Self.emptyDot)
                            .frame(maxWidth: .infinity, minHeight: Self.fullDot)
                            .opacity(shown ? 1 : 0)
                            .scaleEffect(shown ? 1 : Self.hiddenScale)
                            .animation(reduceMotion ? nil : .easeOut(duration: Theme.changeSeconds).delay(delay(column: column, row: row)), value: shown)
                    }
                }
            }
            RuleLine()
            HStack(spacing: 0) {
                ForEach(Array(weeks.letters.enumerated()), id: \.offset) { column, letter in
                    Text(letter)
                        .font(.caption2.weight(weeks.usualColumns.contains(column) ? .semibold : .regular))
                        .foregroundStyle(weeks.usualColumns.contains(column) ? Theme.success : Theme.textMuted)
                        .frame(maxWidth: .infinity)
                }
            }
            Text("Your last 4 weeks: each dot is a day you worked out, and your usual days are green.")
                .font(.caption)
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Theme.xs)
        }
        .onAppear { shown = true }
        .accessibilityElement()
        .accessibilityLabel("Your last 4 weeks: \(weeks.workoutDays) days with a workout.")
    }

    /// When a dot starts to draw in.
    private func delay(column: Int, row: Int) -> Double { Double(column) * Self.columnDelay + Double(row) * Self.rowDelay }
}
