import SwiftUI

/// A quiet footnote with one or two text buttons after it: what was just stopped, a calendar that is off. The buttons go
/// under the words when the two don't fit side by side.
struct NoteRow<Buttons: View>: View {
    let words: Text
    /// The warning colour is for what the person should know about or act on.
    var color = Theme.textMuted
    @ViewBuilder var buttons: Buttons

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let layout =
            textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Theme.md))
        layout {
            words
                .font(.footnote)
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Theme.md) { buttons }
                .buttonStyle(TapTargetButtonStyle(font: .footnote, weight: .medium))
        }
    }
}

/// One line in the warning colour: what didn't go through, or couldn't be worked out.
struct WarningLine: View {
    let words: String

    var body: some View {
        Text(words)
            .font(.footnote)
            .foregroundStyle(Theme.warning)
            .fixedSize(horizontal: false, vertical: true)
    }
}
