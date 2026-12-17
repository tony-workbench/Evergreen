import SwiftUI

/// "What leaves this phone" under a short line: the whole of it, for someone deciding, one tap away.
struct MoreDetail: View {
    let title: LocalizedStringKey
    let words: Text
    @State private var open = false

    init(_ title: LocalizedStringKey, words: Text) {
        self.title = title
        self.words = words
    }

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            words
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, Theme.sm)
        } label: {
            Text(title)
                .font(.footnote)
                .foregroundStyle(Theme.accent)
                .frame(maxWidth: .infinity, minHeight: TapTargetButtonStyle.minSide, alignment: .leading)
        }
        .tint(Theme.accent)
    }
}
