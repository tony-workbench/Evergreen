import SwiftUI

/// "Pick another time" on the Moved card, with its choices attached to the
/// button so the dialog presents from it. The card's VoiceOver action opens it
/// through the same binding.
struct PickAnotherTimeButton: View {
    let item: PlanItem
    @Binding var isPresented: Bool

    var body: some View {
        Button("Pick another time", action: open)
            .buttonStyle(GhostButtonStyle())
            .pickAnotherTime(for: item, isPresented: $isPresented)
    }

    private func open() {
        isPresented = true
    }
}

extension View {
    /// The "Pick another time" choices for a workout: an hour earlier, an hour
    /// or two later, or tomorrow at the same time.
    func pickAnotherTime(for item: PlanItem, isPresented: Binding<Bool>) -> some View {
        modifier(PickAnotherTime(item: item, isPresented: isPresented))
    }
}

private struct PickAnotherTime: ViewModifier {
    let item: PlanItem
    @Binding var isPresented: Bool

    @Environment(AppModel.self) private var model

    /// The other times offered on the same day, in minutes from the workout's own.
    private static let sameDayMinutes = [-60, 60, 120]
    /// A choice starts at least this long from now, in seconds, and no later than this hour.
    private static let notice: TimeInterval = 15 * 60
    private static let latestHour = 22

    func body(content: Content) -> some View {
        content.confirmationDialog(title, isPresented: $isPresented, titleVisibility: .visible) {
            ForEach(alternatives, id: \.self) { start in
                Button(label(for: start)) { model.move(item, to: start) }
            }
        }
    }

    /// "Move Saturday's run"
    private var title: String {
        String(localized: "Move \(item.slot.start.formatted(.dateTime.weekday(.wide)))’s \(Activity.noun(item.slot))")
    }

    private var alternatives: [Date] {
        let calendar = Calendar.current
        let start = item.slot.start
        let earliest = model.now.addingTimeInterval(Self.notice)
        let latest = calendar.date(bySettingHour: Self.latestHour, minute: 0, second: 0, of: start) ?? start
        let sameDay = Self.sameDayMinutes
            .compactMap { calendar.date(byAdding: .minute, value: $0, to: start) }
            .filter { $0 >= earliest && $0 <= latest }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: start).map { [$0] } ?? []
        return sameDay + tomorrow
    }

    private func label(for date: Date) -> String {
        guard !Calendar.current.isDate(date, inSameDayAs: model.now) else { return date.clock }
        return "\(ActionCopy.when(date, now: model.now).capitalized) \(date.clock)"
    }
}
