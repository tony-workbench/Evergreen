import AuthenticationServices
import SwiftUI

/// Opens Google's own sign-in page in the system's sheet, then plans again around what is on that calendar.
struct GoogleConnectButton: View {
    let title: LocalizedStringKey

    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var web

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Button {
            Task {
                await model.connectGoogle { page, scheme in try await web.authenticate(using: page, callbackURLScheme: scheme) }
            }
        } label: {
            model.google.connecting ? Text("Connecting…") : Text(title)
        }
        .disabled(model.google.connecting || model.google.ending)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier("google.connect")
    }

    /// Names the calendar, which the words on the button leave to the line beside it.
    private var spoken: Text {
        if model.google.connecting { return Text("Connecting to Google Calendar") }
        return model.google.standing == .ended ? Text("Connect Google Calendar again") : Text("Connect Google Calendar")
    }
}

/// Why the last try to connect or read Google Calendar failed, under its row.
struct GoogleProblem: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let problem = model.google.problem {
            WarningLine(words: problem)
                .accessibilityIdentifier("google.problem")
        }
    }
}

/// Shown on Today when Google ended the sign-in: what was read before still counts, but nothing new comes in.
struct GoogleEndedNotice: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NoteRow(words: Text("I can’t see new events in your Google Calendar.")) { GoogleConnectButton("Connect again") }
            GoogleProblem()
        }
    }
}
