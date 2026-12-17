import SwiftUI

/// The days something happens on, as seven letters from Monday: a marked
/// day is filled, the others are faint. With `onTap`, a marked day can be tapped.
struct DayDots: View {
    /// Monday 0 to Sunday 6.
    let marked: Set<Int>
    var onTap: ((Int) -> Void)? = nil

    static let letters = ["M", "T", "W", "T", "F", "S", "S"]
    static let names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    /// The gap between two days, the side of a day's dot, and the width a tappable day takes.
    private static let spacing: CGFloat = 6
    private static let smallestDot: CGFloat = 24
    /// The widest dot that still lets a week fit the narrowest phone.
    private static let widestDot: CGFloat = 38
    private static let tapWidth: CGFloat = 32
    /// How far a letter shrinks rather than leave its dot.
    private static let smallestLetter: CGFloat = 0.5
    /// The dot grows with the text size.
    @ScaledMetric(relativeTo: .caption) private var scaledDot = smallestDot
    private var dotSide: CGFloat { min(max(scaledDot, Self.smallestDot), Self.widestDot) }
    private var tapWidth: CGFloat { max(dotSide, Self.tapWidth) }
    /// How faint an unmarked day's dot is.
    private static let faintOpacity = 0.5

    var body: some View {
        HStack(spacing: Self.spacing) {
            ForEach(UserRules.weekdays, id: \.self) { day in
                let on = marked.contains(day)
                let dot = Text(Self.letters[day])
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(on ? Theme.surface : Theme.textMuted)
                    .lineLimit(1)
                    .minimumScaleFactor(Self.smallestLetter)
                    .padding(Theme.xxs)
                    .frame(width: dotSide, height: dotSide)
                    .background(on ? Theme.text : Theme.rule.opacity(Self.faintOpacity), in: .circle)
                if let onTap, on {
                    Button { onTap(day) } label: { dot.frame(width: tapWidth, height: TapTargetButtonStyle.minSide) }
                        .accessibilityLabel("\(Self.names[day]). Stop using this day")
                } else {
                    dot.frame(width: onTap == nil ? dotSide : tapWidth,
                              height: onTap == nil ? dotSide : TapTargetButtonStyle.minSide)
                        .accessibilityLabel(on ? Self.names[day] : "")
                        .accessibilityHidden(!on)
                }
            }
        }
    }
}
