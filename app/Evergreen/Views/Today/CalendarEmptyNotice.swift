import SwiftUI

/// Shown on Today when the calendar may be read but holds nothing: most often the person's events are in an account this
/// iPhone's Calendar doesn't have, such as Google. One quiet line, a way to connect it, and "Not now", which puts it away.
struct CalendarEmptyNotice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            NoteRow(words: words) {
                if model.google.isOffered { GoogleConnectButton("Connect") }
                Button("Not now") { model.calendarReallyIsEmpty() }
                    .accessibilityHint("Puts this away")
                    .accessibilityIdentifier("today.calendarEmpty.ok")
            }
            GoogleProblem()
        }
    }

    private var words: Text {
        model.google.isOffered
            ? Text("Your iPhone’s calendar is empty. Plan in Google? I only read when and where, never titles.")
            : Text("Your iPhone’s calendar is empty. Plan in Google? Add it in Settings › Apps › Calendar › Calendar Accounts.")
    }
}
