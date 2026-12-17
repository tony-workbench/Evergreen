import SwiftUI

/// Today's hero when the agent has nothing to show or ask: the next workout,
/// with when, how long and why in plain words, under that hour's sky.
struct NextWorkoutCard: View {
    @Environment(AppModel.self) private var model
    @State private var picking = false

    var body: some View {
        SceneHero(headline: headline, sky: model.sky(for: model.nextWorkout?.slot.start), buddy: weekDone ? .cheering : .greeting) {
            if let item = model.nextWorkout {
                Text("\(item.slot.minutes) minutes" + (item.slot.place.map { ", \($0)" } ?? "") + ".")
                    .font(.body)
                    .foregroundStyle(Theme.text)
                if let day = model.homeDay(for: item.slot) {
                    WorkoutMoves(day: day, minutes: item.slot.minutes)
                } else if let reason = model.reason(for: item) {
                    Text(reason)
                        .font(.footnote)
                        .foregroundStyle(Theme.textMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if model.canMove(item) { PickAnotherTimeButton(item: item, isPresented: $picking) }
            }
        }
    }

    private var weekDone: Bool { model.nextWorkout == nil && !model.plan.isEmpty }

    private var headline: String {
        guard let item = model.nextWorkout else {
            return model.plan.isEmpty ? "Nothing planned yet." : "That’s the week. Nice work."
        }
        return "\(Activity.title(item.slot)) \(ActionCopy.when(item.slot.start, now: model.now)) at \(item.slot.start.clock)"
    }
}
