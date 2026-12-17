import SwiftUI

/// An answer in a tour example: an outline that turns ink once it is the one chosen. The page's filled button stays "Next".
struct TourAnswerButton: View {
    let words: String
    let isOn: Bool
    /// Goes up when the example presses it by itself.
    let pulse: Int
    let action: () -> Void

    /// How far the words shrink to stay on one line where three answers share the width.
    private static let smallestScale: CGFloat = 0.8

    init(_ words: String, isOn: Bool = false, pulse: Int = 0, action: @escaping () -> Void) {
        self.words = words
        self.isOn = isOn
        self.pulse = pulse
        self.action = action
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Theme.radiusButton, style: .continuous)
        Button(action: action) {
            Text(words)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
                .minimumScaleFactor(Self.smallestScale)
                .foregroundStyle(isOn ? Theme.surface : Theme.text)
                .padding(.horizontal, Theme.sm)
                .frame(maxWidth: .infinity, minHeight: TapTargetButtonStyle.minSide)
                .background { if isOn { shape.fill(Theme.text) } else { shape.strokeBorder(Theme.controlBorder, lineWidth: Theme.borderWidth) } }
                .overlay { TourPulse(fired: pulse) }
                .contentShape(shape)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("tour.answer.\(words)")
    }
}

/// "Tap a day to add a workout, again to change it": the example can be played with.
struct TourHint: View {
    let words: LocalizedStringResource

    init(_ words: LocalizedStringResource) { self.words = words }

    var body: some View {
        Label(words, systemImage: "hand.tap")
            .font(.footnote.weight(.medium))
            .foregroundStyle(Theme.textMuted)
    }
}
