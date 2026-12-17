import SwiftUI

/// Another day's session, to look at before it comes. When it isn't worked out yet, it can be worked out now.
struct DayPreview: View {
    let day: HomeWeek.Day
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var working = false

    var body: some View {
        NavigationStack {
            List {
                Group {
                    if let content = model.homeWeekContent[day.day] {
                        if let reason = model.homeWeekReasons[day.day] { Section { AIPickedNote(reason: reason) } }
                        Section("About \(content.minutes) minutes") {
                            ForEach(content.items) { item in itemLine(item) }
                        }
                    } else {
                        empty
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .navigationTitle(day.weekday)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { SheetDoneButton { dismiss() }.accessibilityIdentifier("week.preview.done") } }
            .accessibilityIdentifier("week.preview.\(day.day)")
        }
    }

    @ViewBuilder private func itemLine(_ item: WorkoutContent.Item) -> some View {
        if let move = model.movement(item.movementId) {
            VStack(alignment: .leading, spacing: Theme.xxs) {
                MovementThumb(move: move)
                Text(move.name).font(.body).foregroundStyle(Theme.text)
                Text(amount(item, move))
                    .font(.footnote).foregroundStyle(Theme.textMuted)
            }
            .frame(minHeight: TapTargetButtonStyle.minSide, alignment: .leading)
        }
    }

    /// "3 sets of 8–12, 6 litres of water, lowered slower"
    private func amount(_ item: WorkoutContent.Item, _ move: Movement) -> String {
        [
            String(localized: "\(item.sets) sets of \(item.target(sides: move.sides))"), item.load.map { BackpackWater.words($0) },
            item.slow == true ? String(localized: "lowered slower") : nil,
        ].compactMap(\.self).joined(separator: ", ")
    }

    /// Nothing worked out for the day yet: why, and a button that works it out now.
    private var empty: some View {
        VStack(alignment: .leading, spacing: Theme.sm) {
            Text("What this day holds isn’t worked out yet. It’s worked out from what you do on the days before it.")
                .font(.body).foregroundStyle(Theme.textMuted).fixedSize(horizontal: false, vertical: true)
            Button(working ? "Working it out…" : "Work it out now") {
                working = true
                Task {
                    await model.fillHomeWeek()
                    working = false
                }
            }
            .buttonStyle(TapTargetButtonStyle())
            .disabled(working)
            .accessibilityIdentifier("week.preview.workOut")
        }
    }
}
