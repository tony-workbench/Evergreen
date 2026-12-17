import SwiftUI

/// The days something happens on, as seven letters from Monday: a marked
/// day is filled, the others are faint. With `onTap`, a marked day can be tapped.
struct DayDots: View {
    /// Monday 0 to Sunday 6.
    let marked: Set<Int>
    var onTap: ((Int) -> Void)? = nil

    /// Monday first, in the person's language.
    static let letters = mondayFirst(Calendar.current.veryShortStandaloneWeekdaySymbols)
    static let names = mondayFirst(Calendar.current.standaloneWeekdaySymbols)

    /// The system's lists start on Sunday.
    private static func mondayFirst(_ symbols: [String]) -> [String] { Array(symbols.dropFirst()) + symbols.prefix(1) }

    private static let smallestDot: CGFloat = 24
    /// The widest dot that still lets a week fit the narrowest phone.
    private static let widestDot: CGFloat = 38
    /// How far a letter shrinks rather than leave its dot.
    private static let smallestLetter: CGFloat = 0.5
    /// The dot grows with the text size.
    @ScaledMetric(relativeTo: .caption) private var scaledDot = smallestDot
    private var dotSide: CGFloat { min(max(scaledDot, Self.smallestDot), Self.widestDot) }
    /// The days in a row when a whole week of tap targets is wider than the screen.
    private static let shortRow = 4

    var body: some View {
        if onTap == nil {
            HStack(spacing: Theme.xs) { ForEach(UserRules.weekdays, id: \.self) { still($0) } }
        } else {
            ViewThatFits(in: .horizontal) {
                tappable(Array(UserRules.weekdays))
                VStack(alignment: .leading, spacing: 0) {
                    tappable(Array(UserRules.weekdays.prefix(Self.shortRow)))
                    tappable(Array(UserRules.weekdays.dropFirst(Self.shortRow)))
                }
            }
            // The first dot, not the edge of its tap target, lines up with the words above it.
            .padding(.leading, (dotSide - TapTargetButtonStyle.minSide) / 2)
        }
    }

    /// Days side by side, each a full tap target; only a marked one can be tapped.
    private func tappable(_ days: [Int]) -> some View {
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                if let onTap, marked.contains(day) {
                    Button {
                        onTap(day)
                    } label: {
                        dot(day).frame(width: TapTargetButtonStyle.minSide, height: TapTargetButtonStyle.minSide).contentShape(.rect)
                    }
                    .accessibilityLabel("\(Self.names[day]). Stop using this day")
                } else {
                    still(day).frame(width: TapTargetButtonStyle.minSide, height: TapTargetButtonStyle.minSide)
                }
            }
        }
    }

    private func still(_ day: Int) -> some View {
        dot(day)
            .accessibilityLabel(marked.contains(day) ? Self.names[day] : "")
            .accessibilityHidden(!marked.contains(day))
    }

    private func dot(_ day: Int) -> some View {
        let on = marked.contains(day)
        return Text(Self.letters[day])
            .font(.caption.weight(.semibold))
            .foregroundStyle(on ? Theme.surface : Theme.textMuted)
            .lineLimit(1)
            .minimumScaleFactor(Self.smallestLetter)
            .padding(Theme.xxs)
            .frame(width: dotSide, height: dotSide)
            .background(on ? Theme.text : Theme.rule.opacity(Theme.faintOpacity), in: .circle)
    }
}
