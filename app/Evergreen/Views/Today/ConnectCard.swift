import SwiftUI

/// Today's hero until an AI key is connected: one calm card and its button.
struct ConnectCard: View {
    let connect: () -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        SceneHero(headline: String(localized: "Connect your AI key to get your plan"), sky: model.sky(for: nil), size: Theme.sceneQuestionSize) {
            Text("Your calendar and what I remember are still here.")
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
            Button("Connect", action: connect)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, Theme.sm)
        }
    }
}
