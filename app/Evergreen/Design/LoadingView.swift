import SwiftUI

/// What a screen shows while it works something out: the buddy walking, and one line on what it is doing. It stands
/// still under Reduce Motion (`WalkingBuddy`). VoiceOver reads the line.
struct LoadingView: View {
    let words: LocalizedStringKey

    init(_ words: LocalizedStringKey) { self.words = words }

    private static let buddyHeight: CGFloat = 96

    var body: some View {
        VStack(spacing: Theme.md) {
            WalkingBuddy()
                .frame(height: Self.buddyHeight)
                .accessibilityHidden(true)
            Text(words)
                .font(.body)
                .foregroundStyle(Theme.textMuted)
                .multilineTextAlignment(.center)
        }
        .padding(Theme.md)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(words))
        .accessibilityAddTraits(.updatesFrequently)
    }
}
