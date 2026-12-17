import SwiftUI

/// A busy week: grey blocks are the calendar, and workouts of different kinds drop into the gaps. It plays once and stays on its
/// last picture; a tap puts a workout in a day's free time, each further tap another kind, and after the last it is free again.
struct TourWeekExample: View {
    /// Asks the buddy for its reaction.
    let react: () -> Void

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }
    /// How many kinds each day has been through, by its place in the week; 0 or nothing is a free day.
    @State private var placed: [Int: Int] = [:]
    @State private var touched = false

    private struct Day {
        let name: String
        /// Busy time, from and to, as shares of the day's column.
        let busy: [ClosedRange<CGFloat>]
        /// Where the free time is that a workout fits in, and the sky at that hour.
        let free: (top: CGFloat, sky: Sky)
    }

    private static let days = [
        Day(name: "Monday", busy: [0.46...0.72, 0.78...1], free: (0, .morning)),
        Day(name: "Tuesday", busy: [0...0.2, 0.26...0.54], free: (0.6, .evening)),
        Day(name: "Wednesday", busy: [0...0.24, 0.3...0.52], free: (0.58, .evening)),
        Day(name: "Thursday", busy: [0.46...0.66, 0.72...1], free: (0, .morning)),
        Day(name: "Friday", busy: [0...0.24, 0.74...1], free: (0.29, .noon)),
        Day(name: "Saturday", busy: [0...0.18], free: (0.28, .noon)),
        Day(name: "Sunday", busy: [0.5...0.75], free: (0.04, .morning)),
    ]
    /// The kinds to choose from, those with names that fit a narrow day. Each day starts at its own place in them, so the week is a mix.
    private static let kinds: [ActivityKind] = [.run, .walk, .yoga, .ride, .swim]
    /// The days it fills by itself, in order.
    private static let shown = [0, 2, 4]
    private static let columnHeight: CGFloat = 124
    private static let workoutHeight: CGFloat = 50
    private static let workoutSky: CGFloat = 28
    private static let corner: CGFloat = 8

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.md) {
            HStack(alignment: .top, spacing: Theme.xs) {
                ForEach(Array(Self.days.enumerated()), id: \.offset) { index, day in column(day, index) }
            }
            HStack(spacing: Theme.lg) {
                legend("Your calendar") { Theme.rule }
                legend("Your workouts") { SkyPicture(sky: .morning, picture: 12) }
            }
            TourHint("Tap a day to add a workout, again to change it")
        }
        .task(id: touched) {
            guard !touched else { return }
            let script = TourScript(reduceMotion: reduceMotion)
            await script.wait(1.2)
            for day in Self.shown where !Task.isCancelled {
                script.change(0.3) { placed[day] = 1 }
                await script.wait(0.5)
            }
            if !Task.isCancelled { react() }
        }
    }

    private func tap(_ index: Int) {
        touched = true
        withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.3)) {
            placed[index] = ((placed[index] ?? 0) + 1) % (Self.kinds.count + 1)
        }
        if kind(index) != nil { react() }
    }

    /// The kind of workout on a day, or nil when it is free.
    private func kind(_ index: Int) -> ActivityKind? {
        guard let turn = placed[index], turn > 0 else { return nil }
        return Self.kinds[(index + turn - 1) % Self.kinds.count]
    }

    private func column(_ day: Day, _ index: Int) -> some View {
        let kind = kind(index)
        let on = kind != nil
        return Button { tap(index) } label: {
            VStack(spacing: Theme.xs) {
                ZStack(alignment: .top) {
                    shape.fill(Theme.surface)
                    ForEach(Array(day.busy.enumerated()), id: \.offset) { _, busy in
                        shape.fill(Theme.rule)
                            .frame(height: (busy.upperBound - busy.lowerBound) * Self.columnHeight)
                            .offset(y: busy.lowerBound * Self.columnHeight)
                    }
                    block(kind ?? Self.kinds[index % Self.kinds.count], day.free.sky)
                        .offset(y: day.free.top * Self.columnHeight - (on ? 0 : Theme.lg))
                        .opacity(on ? 1 : 0)
                }
                .frame(height: Self.columnHeight, alignment: .top)
                Text(day.name.prefix(1)).font(.caption2.weight(.medium)).foregroundStyle(Theme.textMuted)
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(RowPressStyle())
        // One element a day: its picture and letter are said by the label and the value.
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tap(index) }
        .accessibilityLabel(day.name)
        .accessibilityValue(kind.map { "\($0.displayName) added" } ?? "Free")
        .accessibilityIdentifier("tour.day.\(index)")
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Self.corner, style: .continuous) }

    private func block(_ kind: ActivityKind, _ sky: Sky) -> some View {
        TourWorkoutBlock(words: kind.displayName, sky: sky, skyHeight: Self.workoutSky)
            .frame(height: Self.workoutHeight)
            .clipShape(shape)
    }

    private func legend(_ words: String, @ViewBuilder swatch: () -> some View) -> some View {
        HStack(spacing: Theme.sm) {
            swatch().frame(width: 18, height: 18).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            Text(words).font(.footnote).foregroundStyle(Theme.text)
        }
    }
}

/// "Yoga" on a hill under its sky, as on Today's week picture.
private struct TourWorkoutBlock: View {
    let words: String
    let sky: Sky
    let skyHeight: CGFloat
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            SkyPicture(sky: sky, picture: skyHeight).frame(height: skyHeight)
            Text(words)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(sky.wordHill(dark: scheme == .dark))
        }
    }
}
