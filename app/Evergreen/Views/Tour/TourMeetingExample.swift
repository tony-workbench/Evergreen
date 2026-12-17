import SwiftUI

/// An evening on the calendar: "Team sync" lands on the 6 PM run, and the run slides to 7 PM, marked "Moved". It plays
/// once and stays on its last picture; "Undo" puts the evening back, and "Add a meeting" plays it again.
struct TourMeetingExample: View {
    /// Asks the buddy for its reaction.
    let react: () -> Void

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }
    @State private var meeting = false
    @State private var moved = false
    @State private var touched = false

    private static let hours = ["6 PM", "7 PM", "8 PM"]
    private static let hourHeight: CGFloat = 60
    private static let labels: CGFloat = 52
    /// A block leaves this much of its hour free, and starts this far under the line.
    private static let gap: CGFloat = 4
    private static let corner: CGFloat = 10

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.md) {
            evening
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(moved ? "Team sync at 6 PM. Run moved to 7 PM." : "Run at 6 PM.")
                .accessibilityIdentifier("tour.evening")
            TourAnswerButton(moved ? "Undo" : "Add a meeting at 6 PM") { tap() }
        }
        .task(id: touched) {
            guard !touched else { return }
            let script = TourScript(reduceMotion: reduceMotion)
            await script.wait(1.2)
            await land(script)
        }
    }

    /// The meeting comes in, and the run gives way.
    private func land(_ script: TourScript) async {
        if Task.isCancelled { return }
        script.change(0.35) { meeting = true }
        await script.wait(0.9)
        if Task.isCancelled { return }
        script.change(0.45) { moved = true }
        await script.wait(0.5)
        if !Task.isCancelled { react() }
    }

    private func tap() {
        touched = true
        let script = TourScript(reduceMotion: reduceMotion)
        if moved {
            script.change(0.35) { (meeting, moved) = (false, false) }
        } else {
            Task { await land(script) }
        }
    }

    private var evening: some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(Self.hours, id: \.self) { hour in
                    HStack(alignment: .top, spacing: Theme.sm) {
                        Text(hour).font(.footnote).foregroundStyle(Theme.textMuted).frame(width: Self.labels, alignment: .leading)
                        Rectangle().fill(Theme.rule).frame(height: Theme.borderWidth).padding(.top, Theme.sm)
                    }
                    .frame(height: hour == Self.hours.last ? nil : Self.hourHeight, alignment: .top)
                }
            }
            ZStack(alignment: .top) {
                block("Team sync", note: nil, words: Theme.text, fill: Theme.rule)
                    .offset(x: meeting ? 0 : 60)
                    .opacity(meeting ? 1 : 0)
                block("Run", note: moved ? "Moved" : nil, words: Theme.onAccent, fill: Theme.planned)
                    .offset(y: moved ? Self.hourHeight : 0)
                    // The meeting lands on the run, so it is over it until the run has gone.
                    .zIndex(meeting && !moved ? -1 : 1)
            }
            .padding(.leading, Self.labels + Theme.sm)
            .padding(.top, Theme.sm + Self.gap)
        }
    }

    private func block(_ title: String, note: String?, words: Color, fill: Color) -> some View {
        HStack {
            Text(title).font(.body.weight(.semibold))
            Spacer()
            if let note { Text(note).font(.footnote.weight(.semibold)) }
        }
        .foregroundStyle(words)
        .padding(.horizontal, Theme.md)
        .frame(height: Self.hourHeight - Self.gap * 2)
        .background(fill, in: RoundedRectangle(cornerRadius: Self.corner, style: .continuous))
    }
}
