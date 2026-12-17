import SwiftUI

/// The one text button: coral words, like everything that can be tapped, whose whole frame, at least `minSide` by
/// `minSide` points, takes the tap. One with the destructive role is in the warning colour. On a sky, where coral is too
/// close to the colour behind it, the words are ink: pass `color: Theme.text` there and nowhere else.
struct TapTargetButtonStyle: ButtonStyle {
    /// The smallest side of anything tapped (Apple's 44 points).
    static let minSide: CGFloat = 44
    var color: Color = Theme.accent
    /// `.footnote` beside a footnote or in a row; body everywhere else.
    var font: Font = .body
    var weight: Font.Weight = .regular
    /// Fills the width it is given, for buttons side by side.
    var fills = false
    /// Drawn with an outline (a secondary action on the workout page), at least 3:1 against the surface.
    var outlined = false

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font.weight(weight))
            .foregroundStyle(!isEnabled ? Theme.textMuted : configuration.role == .destructive ? Theme.warning : color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, outlined ? Theme.sm : 0)
            .frame(minWidth: Self.minSide, maxWidth: fills ? .infinity : nil, minHeight: Self.minSide)
            .background {
                if outlined {
                    RoundedRectangle(cornerRadius: Theme.radiusButton).strokeBorder(Theme.controlBorder, lineWidth: Theme.borderWidth)
                }
            }
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? Theme.pressedOpacity : 1)
    }
}
