import SwiftUI

/// "Connect your AI", the last onboarding step: the same AI service block
/// as Settings, with where a key comes from. It can be put off.
struct ConnectAIView: View {
    let onDone: () -> Void

    @Environment(AppModel.self) private var model
    @State private var showKeyPage = false
    /// The service shown in the block; the button below opens the page for its key.
    @State private var service = AIService.gemini

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.sm) {
                    header
                    AIServiceBlock(service: $service)
                    if service.keyPage != nil { getKeyButton }
                }
                .padding(.top, Theme.xl)
            }
            .scrollDismissesKeyboard(.interactively)
            leaveButton
        }
        .padding(.horizontal, Theme.md)
        .padding(.bottom, Theme.lg)
        .background(Theme.surface)
        .sheet(isPresented: $showKeyPage) { if let page = service.keyPage { SafariView(url: page).ignoresSafeArea() } }
    }

    @ViewBuilder private var header: some View {
        Text("Connect your AI")
            .agentFont(Theme.heroTitleSize, relativeTo: .largeTitle)
            .foregroundStyle(Theme.text)
            .accessibilityAddTraits(.isHeader)
        Text("It works out your plan.")
            .font(.body)
            .foregroundStyle(Theme.text)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, Theme.sm)
    }

    /// "Done" once a key is connected; until then the quiet way out ("Not now").
    @ViewBuilder private var leaveButton: some View {
        if model.aiConnected {
            Button("Done", action: onDone)
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("connect.done")
        } else {
            Button("Not now", action: onDone)
                .font(.body)
                .foregroundStyle(Theme.textMuted)
                .frame(maxWidth: .infinity, minHeight: TapTargetButtonStyle.minSide)
                .accessibilityIdentifier("connect.leave")
        }
    }

    /// Where a key comes from: the service's own page, which changes with the service chosen above.
    private var getKeyButton: some View {
        Button(service.getKeyWords) { showKeyPage = true }
            .buttonStyle(TapTargetButtonStyle())
            .accessibilityHint("Opens \(service.keyPage?.host() ?? "its page") in Safari inside the app")
            .accessibilityIdentifier("connect.getKey")
    }
}
