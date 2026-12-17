import SwiftUI

/// A meeting on a planned workout, in Today's hero: "A meeting lands on your run tomorrow. Move it to 7:45 AM?" "Move"
/// moves it there, "Keep it" leaves it for good, and "Pick another time" opens the usual choices. Nothing moves before a tap.
struct ClashCard: View {
    let clash: MeetingClash

    @Environment(AppModel.self) private var model
    @State private var picking = false
    @State private var busy = false

    private var item: PlanItem? { model.plan.first { $0.id == clash.item } }

    var body: some View {
        SceneHero(
            headline: ClashWords.headline(clash, now: model.now, calendar: model.calendar), sky: model.sky(for: clash.slot.start),
            size: Theme.sceneQuestionSize
        ) {
            Text(ClashWords.detail(clash))
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: Theme.sm) {
                if clash.proposed != nil { moveButton }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Theme.sm) { otherAnswers }
                    VStack(spacing: Theme.sm) { otherAnswers }
                }
            }
            .padding(.top, Theme.sm)
        }
        .disabled(busy)
    }

    private var moveButton: some View {
        Button("Move") {
            busy = true
            Task {
                await model.moveOffMeeting(clash)
                busy = false
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .accessibilityHint("Moves it to the free time")
        .accessibilityIdentifier("clash.move")
    }

    @ViewBuilder private var otherAnswers: some View {
        Button("Keep it") { Task { await model.keepOnMeeting(clash) } }
            .buttonStyle(GhostButtonStyle())
            .accessibilityHint("Leaves the workout where it is, and doesn’t ask again")
            .accessibilityIdentifier("clash.keep")
        if let item {
            PickAnotherTimeButton(item: item, isPresented: $picking)
                .accessibilityIdentifier("clash.pick")
        }
    }
}

/// Why the last answer about a clash moved nothing.
struct ClashNoteRow: View {
    let note: String

    @Environment(AppModel.self) private var model

    var body: some View {
        NoteRow(words: Text(note), color: Theme.warning) {
            Button("OK") { model.clashNote = nil }
                .accessibilityIdentifier("today.clashNote.ok")
        }
    }
}
