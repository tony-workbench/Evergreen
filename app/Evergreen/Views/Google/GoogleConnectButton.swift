import AuthenticationServices
import SwiftUI

/// Opens Google's own sign-in page in the system's sheet, then plans again around what is on that calendar.
struct GoogleConnectButton: View {
    let title: String

    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var web

    init(_ title: String) { self.title = title }

    var body: some View {
        Button(model.google.connecting ? "Connecting…" : title) {
            Task {
                await model.connectGoogle { page, scheme in try await web.authenticate(using: page, callbackURLScheme: scheme) }
            }
        }
        .disabled(model.google.connecting || model.google.ending)
        .accessibilityLabel(model.google.connecting ? "Connecting to Google Calendar" : title.contains("Google") ? title : "\(title) Google Calendar")
        .accessibilityIdentifier("google.connect")
    }
}

/// Why the last try to connect Google Calendar failed, under its button.
struct GoogleProblem: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let problem = model.google.problem {
            Text(problem)
                .font(.footnote)
                .foregroundStyle(Theme.warning)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("google.problem")
        }
    }
}

/// Shown on Today when Google ended the sign-in: what was read before still counts, but nothing new comes in.
struct GoogleEndedNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.sm) {
            Text("I can’t see new events in your Google Calendar")
                .font(.headline)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            GoogleConnectButton("Connect again").buttonStyle(GhostButtonStyle())
            GoogleProblem()
        }
        .padding(.vertical, Theme.md)
    }
}
