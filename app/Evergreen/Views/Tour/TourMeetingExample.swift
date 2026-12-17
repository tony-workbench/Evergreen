import SwiftUI

/// An evening on the calendar: "Team sync" lands on the 6 PM run, and the run stays until "Move to 7 PM" is tapped; then it
/// slides there, marked "Moved". The meeting comes in once by itself and waits for the tap; "Undo" puts the evening back,
/// and "Add a meeting" plays it again.
struct TourMeetingExample: View {
    /// Asks the buddy for its reaction.
    let react: () -> Void

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }
    @State private var meeting = false
    @State private var moved = false
    @State private var touched = false

    private static let hours = [String(localized: "6 PM"), String(localized: "7 PM"), String(localized: "8 PM")]
    /// An hour, tall enough for a block that reads from arm's length, and the column of hour names beside it.
    private static let hourHeight: CGFloat = 60
    private static let labels: CGFloat = 52
    /// A block leaves this much of its hour free, and starts this far under the line.
    private static let gap = Theme.xs
    /// How far to the right the meeting starts before it slides in.
    private static let meetingFrom: CGFloat = 60
    /// How long the run takes to get to its new hour.
    private static let moveSeconds = 0.45

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.md) {
            evening
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                .accessibilityIdentifier("tour.evening")
            TourAnswerButton(answer) { tap() }
        }
        .task(id: touched) {
            guard !touched else { return }
            let script = TourScript(reduceMotion: reduceMotion)
            await script.wait(Motion.exampleStartSeconds)
            await land(script)
        }
    }

    private var spoken: LocalizedStringKey {
        moved ? "Team sync at 6 PM. Run moved to 7 PM." : meeting ? "Team sync at 6 PM, on top of your run." : "Run at 6 PM."
    }

    private var answer: String {
        moved ? String(localized: "Undo") : meeting ? String(localized: "Move to 7 PM") : String(localized: "Add a meeting at 6 PM")
    }

    /// The meeting comes in over the run, which stays until the tap.
    private func land(_ script: TourScript) async {
        if Task.isCancelled { return }
        script.change(Motion.exampleChangeSeconds) { meeting = true }
        await script.wait(Motion.exampleRestSeconds)
        if !Task.isCancelled { react() }
    }

    private func tap() {
        touched = true
        let script = TourScript(reduceMotion: reduceMotion)
        if moved {
            script.change(Motion.exampleChangeSeconds) { (meeting, moved) = (false, false) }
        } else if meeting {
            script.change(Self.moveSeconds) { moved = true }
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
                        RuleLine().padding(.top, Theme.sm)
                    }
                    .frame(height: hour == Self.hours.last ? nil : Self.hourHeight, alignment: .top)
                }
            }
            ZStack(alignment: .top) {
                block("Team sync", note: nil, words: Theme.text, fill: Theme.rule)
                    .offset(x: meeting ? 0 : Self.meetingFrom)
                    .opacity(meeting ? 1 : 0)
                block("Run", note: moved ? "Moved" : nil, words: Theme.onAccent, fill: Theme.planned)
                    .offset(y: moved ? Self.hourHeight : 0)
                    // The meeting lands on the run, so it is over it until the run is moved.
                    .zIndex(meeting && !moved ? -1 : 1)
            }
            .padding(.leading, Self.labels + Theme.sm)
            .padding(.top, Theme.sm + Self.gap)
        }
    }

    private func block(_ title: LocalizedStringKey, note: LocalizedStringKey?, words: Color, fill: Color) -> some View {
        HStack {
            Text(title).font(.body.weight(.semibold))
            Spacer()
            if let note { Text(note).font(.footnote.weight(.semibold)) }
        }
        .foregroundStyle(words)
        .padding(.horizontal, Theme.md)
        .frame(height: Self.hourHeight - Self.gap * 2)
        .background(fill, in: RoundedRectangle(cornerRadius: Theme.radiusBlock, style: .continuous))
    }
}
