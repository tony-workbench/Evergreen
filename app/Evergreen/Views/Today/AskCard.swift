import SwiftUI

/// The answer to "Ask Evergreen", in Today's hero slot: which agent answered
/// (the scene's headline), one or two lines, and Done. While it works, the
/// buddy walks on the hills.
struct AskCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            switch model.ask {
            case .idle: EmptyView()
            case .working: working
            case .answer(let agent, let text): said(text, by: agent.label)
            case .problem(let text): said(text, by: "Evergreen")
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var working: some View {
        SceneHero(headline: String(localized: "Working on it…"), sky: model.sky(for: nil), buddy: .walking) {
            Button("Cancel", action: model.cancelAsk)
                .buttonStyle(GhostButtonStyle())
                .accessibilityIdentifier("ask.cancel")
        }
    }

    /// An answer or a problem: who said it, the words, and Done.
    private func said(_ text: String, by who: String) -> some View {
        SceneHero(headline: who, sky: model.sky(for: nil), compact: true) {
            Text(text)
                .font(.body)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            done
        }
    }

    private var done: some View {
        Button("Done", action: model.dismissAsk)
            .buttonStyle(GhostButtonStyle())
            .padding(.top, Theme.sm)
            .accessibilityIdentifier("ask.done")
    }
}
