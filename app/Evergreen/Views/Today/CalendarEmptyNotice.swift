import SwiftUI

/// Shown on Today when the calendar may be read but holds nothing: most often the person's events are in an account this
/// iPhone's Calendar doesn't have, such as Google. Connecting it here, and a way to say the calendar really is empty.
struct CalendarEmptyNotice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.sm) {
            Text("I see nothing on your iPhone’s calendar")
                .font(.headline)
                .foregroundStyle(Theme.text)
                .accessibilityAddTraits(.isHeader)
            if model.google.isOffered {
                GoogleConnectButton("Connect Google Calendar").buttonStyle(GhostButtonStyle())
                GoogleProblem()
            } else {
                Text("Use Google Calendar? Add it in Settings › Apps › Calendar › Calendar Accounts, and I’ll plan around it.")
                    .font(.body)
                    .foregroundStyle(Theme.textMuted)
            }
            Button("My calendar is empty") { model.calendarReallyIsEmpty() }
                .buttonStyle(TapTargetButtonStyle())
                .accessibilityHint("Puts this away")
                .accessibilityIdentifier("today.calendarEmpty.ok")
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, Theme.md)
    }
}
