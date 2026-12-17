import SwiftUI

/// One planned workout: the day (with a "Moved" badge when it was moved), what and how long, and the time. Tapping an upcoming one picks another
/// time. Missed ones are muted, never red.
struct PlanRow: View {
    let item: PlanItem

    @Environment(AppModel.self) private var model
    @State private var picking = false

    var body: some View {
        if model.canMove(item) {
            Button(action: pick) { row(showsChevron: true) }
                .buttonStyle(RowPressStyle())
                .accessibilityHint("Picks another time")
                .accessibilityIdentifier("plan.row.\(item.id)")
                .pickAnotherTime(for: item, isPresented: $picking)
        } else {
            row(showsChevron: false)
        }
    }

    private func pick() {
        picking = true
    }

    private func row(showsChevron: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.xxs) {
            HStack(spacing: Theme.sm) {
                day
                Spacer(minLength: Theme.sm)
                Text(item.slot.start.clock)
                    .font(.body.monospacedDigit())
                    .foregroundStyle(isMissed ? Theme.textMuted : Theme.text)
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.textMuted)
                        .accessibilityHidden(true)
                }
            }
            HStack(alignment: .top, spacing: Theme.sm) {
                what
                Spacer(minLength: 0)
                status
            }
        }
        .padding(.vertical, Theme.md)
        .frame(minHeight: TapTargetButtonStyle.minSide)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    /// The day, with "Moved" when it was moved.
    @ViewBuilder private var day: some View {
        Text(SuggestionWords.weekday(item.slot.start, model.calendar))
            .font(.body.weight(.medium))
            .foregroundStyle(isMissed ? Theme.textMuted : Theme.text)
            .strikethrough(isMissed, color: Theme.textMuted)
        if model.movedAction(for: item) != nil { Badge(text: String(localized: "Moved")) }
    }

    /// What and how long, and why, over the whole width.
    private var what: some View {
        VStack(alignment: .leading, spacing: Theme.xxs) {
            Text(detail)
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
            if let reason = model.reason(for: item), !isMissed, model.completion(for: item) == nil {
                Text(reason)
                    .font(.footnote)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, Theme.xxs)
            }
        }
    }

    /// "Strength, 30 minutes."
    private var detail: String {
        let title = Activity.title(item.slot)
        let minutes = item.slot.minutes
        if let place = item.slot.place { return String(localized: "\(title), \(minutes) minutes, \(place).") }
        return String(localized: "\(title), \(minutes) minutes.")
    }

    private var isMissed: Bool { model.isMissed(item) }

    @ViewBuilder
    private var status: some View {
        if model.completion(for: item) != nil {
            Label("Done", systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.success)
        } else if isMissed {
            Text("Next time")
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
        }
    }
}
