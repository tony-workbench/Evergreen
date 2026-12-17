import SwiftUI

/// A workout the person deleted from their calendar: that it left the plan too, with the way back.
struct CalendarRemovalRow: View {
    let removal: CalendarRemoval

    @Environment(AppModel.self) private var model

    var body: some View {
        NoteRow(words: Text(words)) {
            Button("Put it back") { Task { await model.putBack(removal) } }
                .accessibilityHint("Puts the workout on your plan and calendar again")
                .accessibilityIdentifier("removal.putBack")
            Button("OK") { model.dismissRemoval(removal) }
                .accessibilityIdentifier("removal.ok")
        }
        .padding(.vertical, Theme.xs)
    }

    private var words: String {
        let day = SuggestionWords.weekday(removal.slot.start, model.calendar)
        return String(localized: "You took \(day)’s \(Activity.noun(removal.slot)) off your calendar, so it’s off your plan too.")
    }
}
