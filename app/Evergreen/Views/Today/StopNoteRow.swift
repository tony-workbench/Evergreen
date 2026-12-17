import SwiftUI

/// What's left of a suggestion after "Not now" stopped the usual time behind
/// it: "Got it. I won't plan around Sunday 6 AM runs." and Undo.
struct StopNoteRow: View {
    let text: String
    let answerKey: String

    @Environment(AppModel.self) private var model

    var body: some View {
        NoteRow(words: Text(text)) {
            Button("Undo") { Task { await model.undoDecline(answerKey) } }
                .accessibilityHint("Plans around it again")
        }
        .padding(.vertical, Theme.xs)
    }
}
