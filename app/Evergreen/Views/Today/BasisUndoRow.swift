import SwiftUI

/// After "Not true for me": a quiet line saying what is no longer used, with Undo.
struct BasisUndoRow: View {
    let key: String

    @Environment(AppModel.self) private var model

    var body: some View {
        NoteRow(words: Text("Got it. I won’t use \(model.title(for: key)), and planned your week again.")) {
            Button("Undo") { Task { await model.undoRejectBasis() } }
                .accessibilityHint("Uses it again")
        }
    }
}
