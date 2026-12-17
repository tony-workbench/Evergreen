import SwiftUI

/// A workout with the answers the app offers. It plays the main answer once and stays on its result; a tap on
/// any answer shows what that one does.
struct TourAnswerExample: View {
    struct Example {
        struct Workout: Equatable {
            let sky: Sky
            let title: String
            let detail: String
        }

        struct Answer {
            let words: String
            let after: Workout
        }

        let before: Workout
        let answers: [Answer]
        /// The answer it plays by itself.
        let plays: Int
        let hint: String

        static let rain = Example(
            before: .init(sky: .rain, title: "Run, 7 AM", detail: "85% chance of rain"),
            answers: [.init(words: "Move", after: .init(sky: .noon, title: "Run, 2 PM", detail: "Dry, and on your calendar")),
                      .init(words: "Go indoors", after: .init(sky: .rain, title: "Run, 7 AM", detail: "At a gym nearby")),
                      .init(words: "Keep", after: .init(sky: .rain, title: "Run, 7 AM", detail: "Nothing changes"))],
            plays: 0, hint: "Tap an answer")
        static let notNow = Example(
            before: .init(sky: .morning, title: "Run, 6 AM", detail: "40 minutes"),
            answers: [.init(words: "Add to plan", after: .init(sky: .morning, title: "Run, 6 AM", detail: "On your calendar")),
                      .init(words: "Not now", after: .init(sky: .noon, title: "Run, 12 PM", detail: "No more 6 AM runs"))],
            plays: 1, hint: "Tap an answer")
    }

    let example: Example
    /// Asks the buddy for its reaction.
    let react: () -> Void

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }
    @State private var taps = 0
    /// The answer that is pressed, and the one whose result shows.
    @State private var answered: Int?
    @State private var result: Int?
    @State private var touched = false

    init(_ example: Example, react: @escaping () -> Void) {
        self.example = example
        self.react = react
    }

    private var shown: Example.Workout { result.map { example.answers[$0].after } ?? example.before }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.md) {
            row(shown)
                .id(result)
                .transition(reduceMotion ? .identity : .opacity)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("tour.workout")
            HStack(spacing: Theme.sm) {
                ForEach(Array(example.answers.enumerated()), id: \.offset) { index, answer in
                    TourAnswerButton(answer.words, isOn: answered == index, pulse: index == example.plays ? taps : 0) { tap(index) }
                }
            }
            TourHint(example.hint)
        }
        .task(id: touched) {
            guard !touched else { return }
            let script = TourScript(reduceMotion: reduceMotion)
            await script.wait(1.6)
            if Task.isCancelled { return }
            taps += 1
            script.change(0.15) { answered = example.plays }
            await script.wait(0.7)
            if Task.isCancelled { return }
            script.change(0.35) { result = example.plays }
            await script.wait(0.4)
            if !Task.isCancelled { react() }
        }
    }

    private func tap(_ index: Int) {
        touched = true
        TourScript(reduceMotion: reduceMotion).change { (answered, result) = (index, index) }
        react()
    }

    private func row(_ workout: Example.Workout) -> some View {
        HStack(spacing: Theme.md) {
            SkyTile(sky: workout.sky)
            VStack(alignment: .leading, spacing: Theme.xxs) {
                Text(workout.title).font(.title3.weight(.bold)).foregroundStyle(Theme.text)
                Text(workout.detail).font(.body).foregroundStyle(Theme.textMuted)
            }
        }
    }
}
