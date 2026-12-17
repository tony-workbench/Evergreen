import SwiftUI

/// Shown on Today when the plan can't go on the calendar (design state table, Permissions row): the plan stays in the
/// app. One quiet line and a way to turn it on.
struct CalendarOffNotice: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL

    var body: some View {
        NoteRow(words: Text("Calendar is off, so your plan stays in the app and I can’t see your meetings.")) {
            Button("Turn on", action: turnOn)
                .accessibilityLabel("Turn on Calendar")
                .accessibilityIdentifier("today.calendarOff.turnOn")
        }
    }

    /// Asks the first time; after a denial only Settings can turn it on.
    private func turnOn() {
        if model.calendarAccess == .notAsked {
            Task { await model.requestCalendarAccess() }
        } else if let settings = URL(string: UIApplication.openSettingsURLString) {
            openURL(settings)
        }
    }
}
