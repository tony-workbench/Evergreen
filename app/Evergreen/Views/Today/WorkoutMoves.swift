import SwiftUI

/// What a workout at home holds, as its movements' pictures side by side: "Strength" alone doesn't say what to do.
/// A line over them says how many there are, since the last ones wait past the edge of the screen.
/// A tap opens the day with every movement's sets and reps.
struct WorkoutMoves: View {
    let day: HomeWeek.Day
    /// The length the plan gives it: what it holds has to fit.
    let minutes: Int

    @Environment(AppModel.self) private var model
    @State private var open = false

    /// A movement's picture, a little lower than in a day's list (`MovementThumb`).
    private static let pictureHeight: CGFloat = 88
    /// Narrow enough that a third card shows its edge on every iPhone.
    private static let cardWidth: CGFloat = 132

    var body: some View {
        Group {
            if let content = model.homeWeekContent[day.day] {
                VStack(alignment: .leading, spacing: Theme.xs) {
                    Text("\(content.items.count) movements")
                        .font(.footnote)
                        .foregroundStyle(Theme.textMuted)
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: Theme.sm) {
                            ForEach(content.items) { item in
                                if let move = model.movement(item.movementId) { card(move, item) }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                    .scrollClipDisabled()
                }
                .contentShape(.rect)
                .onTapGesture { open = true }
                .accessibilityElement(children: .ignore)
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(content.items.compactMap { model.movement($0.movementId)?.name }.joined(separator: ", "))
                .accessibilityHint("Shows the sets and reps")
                .accessibilityAction { open = true }
                .accessibilityIdentifier("today.moves")
            }
        }
        // Today can come up before the week table has asked what each day holds, or with a shorter session than that was for.
        .task(id: "\(day.day) \(minutes)") {
            if (model.homeWeekContent[day.day]?.minutes ?? .max) > minutes { await model.fillHomeWeek() }
        }
        .sheet(isPresented: $open) { DayPreview(day: day) }
    }

    private func card(_ move: Movement, _ item: WorkoutContent.Item) -> some View {
        VStack(alignment: .leading, spacing: Theme.xxs) {
            MovementThumb(move: move, height: Self.pictureHeight)
            Text(move.name)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.text)
            // Word joiners keep "8–12" on one line.
            Text("\(item.sets) × \(item.target(sides: move.sides))".replacing("–", with: "\u{2060}–\u{2060}"))
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: Self.cardWidth, alignment: .leading)
    }
}
