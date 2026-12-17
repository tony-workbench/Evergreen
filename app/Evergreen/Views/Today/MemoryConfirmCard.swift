import SwiftUI

/// A change to memory waiting for the person: "Forget everything I
/// remember?" with exactly what would be deleted, and Keep or Forget. When
/// the sentence didn't say what, the card asks "one day, or everything?"
/// first. Using a stopped line again is asked the same way, and is nothing to be warned about. Nothing was changed to get
/// here, and nothing is until the change is tapped.
struct MemoryConfirmCard: View {
    let pending: PendingMemory
    @Environment(\.dynamicTypeSize) private var textSize

    @Environment(AppModel.self) private var model

    /// How wide the filled Keep button grows, so the quiet choice beside it keeps its room.
    private static let keepMaxWidth: CGFloat = 140

    var body: some View {
        SceneHero(headline: pending.question, sky: model.sky(for: nil), size: Theme.sceneQuestionSize, compact: true) {
            Text(pending.detail)
                .font(.body)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
            answers.padding(.top, Theme.sm)
        }
    }

    /// The filled button is the safe one; the change itself is quiet text, in the warning colour when it takes something away.
    private var answers: some View {
        let vertical = textSize.isAccessibilitySize || pending == .forgetWhich
        let layout =
            vertical
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.sm))
            : AnyLayout(HStackLayout(spacing: Theme.md))
        return layout {
            Button(givesBack ? "Not now" : "Keep") { model.pendingMemory = nil }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: vertical ? .infinity : Self.keepMaxWidth)
                .accessibilityHint("Changes nothing")
                .accessibilityIdentifier("memoryConfirm.keep")
            if pending == .forgetWhich {
                whichAnswers
            } else {
                choice(Text(pending.confirm), role: givesBack ? nil : .destructive, id: "memoryConfirm.forget") {
                    Task { await model.confirmPendingMemory() }
                }
            }
        }
    }

    /// "Use again": it brings a stopped line back and deletes nothing.
    private var givesBack: Bool {
        if case .restore = pending { return true }
        return false
    }

    /// Neither deletes anything: one opens the days in What I remember, the other asks again about everything.
    @ViewBuilder private var whichAnswers: some View {
        choice(Text("One day"), id: "memoryConfirm.oneDay") {
            model.pendingMemory = nil
            model.memorySheetAsked = true
        }
        choice(Text("Everything"), role: .destructive, id: "memoryConfirm.everything") { model.pendingMemory = .forgetEverything }
    }

    /// A quiet text choice.
    private func choice(_ title: Text, role: ButtonRole? = nil, id: String, action: @escaping () -> Void) -> some View {
        Button(role: role, action: action) { title }
            .buttonStyle(TapTargetButtonStyle())
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(id)
    }
}
