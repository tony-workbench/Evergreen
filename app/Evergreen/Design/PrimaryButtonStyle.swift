import SwiftUI

/// Primary button: solid coral, 48pt tall. One per screen, for the main action. Its words wrap at large text sizes.
/// One that can't be pressed yet is an outline with muted words: a faded fill all but goes away in dark mode.
struct PrimaryButtonStyle: ButtonStyle {
    static let standardHeight: CGFloat = 48
    /// The main buttons to hit mid-workout, and Today's "Start", pinned at the bottom in reach of the thumb.
    static let tallHeight: CGFloat = 56
    static let tall = PrimaryButtonStyle(height: tallHeight)

    var height: CGFloat = PrimaryButtonStyle.standardHeight
    var isReady = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isReady ? Theme.onAccent : Theme.textMuted)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.md)
            .padding(.vertical, Theme.sm)
            .frame(maxWidth: .infinity, minHeight: height)
            .background {
                let shape = RoundedRectangle(cornerRadius: Theme.radiusButton)
                if isReady { shape.fill(Theme.action) } else { shape.strokeBorder(Theme.controlBorder, lineWidth: Theme.borderWidth) }
            }
            .contentShape(.rect(cornerRadius: Theme.radiusButton))
            .opacity(configuration.isPressed ? Theme.pressedFilledOpacity : 1)
    }
}
