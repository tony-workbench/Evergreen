import SwiftUI

/// Today with no key and nothing planned: what connecting a key gives, in
/// three calm lines under the scene. It fills the place of the empty week
/// and has no button of its own; "Connect" above is the one.
struct ConnectGivesSection: View {
    private static let lines = [
        String(localized: "A week planned around your usual days and what’s on your calendar."),
        String(localized: "A reason for every suggestion, from your own Apple Health."),
        String(localized: "Ask in your own words: “find me 30 minutes to walk tomorrow”."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.md) {
            Text("With a key")
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .accessibilityAddTraits(.isHeader)
            lines
            Text("The key stays on this phone and is sent only to the AI service you choose.")
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, Theme.md)
    }

    /// What a key gives, one ruled line each.
    private var lines: some View {
        VStack(alignment: .leading, spacing: 0) {
            RuleLine()
            ForEach(Self.lines, id: \.self) { line in
                Text(line)
                    .font(.body)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: TapTargetButtonStyle.minSide, alignment: .leading)
                    .padding(.vertical, Theme.sm)
                RuleLine()
            }
        }
    }
}
