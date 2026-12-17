import SwiftUI

/// The week under the scene: how it is going in a sentence, "Add all", and
/// the seven days as small pictures.
struct WeekGuide: View {
    @Environment(AppModel.self) private var model
    @State private var addingAll = false

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.sm) {
            Text(weekLine)
                .font(.headline)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            weekView
        }
        .padding(.top, Theme.md)
    }

    /// While a calendar preview waits, the week is the hour-by-hour calendar so its dashed block can be dragged;
    /// otherwise the picture, with "Add all" when there is more than one suggestion.
    @ViewBuilder private var weekView: some View {
        if model.placement != nil {
            WeekCalendar()
        } else {
            WeekPicture()
            if model.offersAddAll { addAllButton }
        }
    }

    private var addAllButton: some View {
        Button {
            addingAll = true
            Task {
                await model.acceptAll()
                addingAll = false
            }
        } label: {
            addingAll ? Text("Adding…") : Text("Add all \(model.openSuggestions.count)")
        }
        .buttonStyle(TapTargetButtonStyle(weight: .semibold))
        .frame(maxWidth: .infinity, alignment: .trailing)
        .disabled(addingAll)
        .accessibilityHint("Adds every suggestion that fits your calendar as it is")
        .accessibilityIdentifier("today.addAll")
    }

    /// "This week: 3 planned, 1 done. Growing nicely!" Counted from the picture's solid blocks, so the numbers are the
    /// ones drawn; the dashed suggestions are counted by "Add all" instead.
    private var weekLine: String {
        let counts = model.weekCounts
        guard counts.planned > 0 else {
            // Planning by the rules, the week's sessions are the days at home, not suggestions on the plan.
            if model.userRules.isOn, let week = model.homeWeek {
                let (planned, done) = model.homeWeekCounts(week)
                if planned > 0 { return String(localized: "This week at home: \(planned) planned, \(done) done. \(Self.cheer(done: done, of: planned))") }
            }
            // Without a suggestion the hero already says nothing is planned.
            return model.topSuggestion != nil
                ? String(localized: "Nothing planned yet. Start with the suggestion above.") : String(localized: "Your week is open.")
        }
        return Self.weekLine(planned: counts.planned, done: counts.done)
    }

    /// "This week: 1 planned, 0 done. Let’s grow."
    static func weekLine(planned: Int, done: Int) -> String {
        String(localized: "This week: \(planned) planned, \(done) done. \(cheer(done: done, of: planned))")
    }

    private static func cheer(done: Int, of total: Int) -> String {
        done == 0 ? String(localized: "Let’s grow.") : done < total ? String(localized: "Growing nicely!") : String(localized: "Fully grown. You did it!")
    }
}
