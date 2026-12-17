import Foundation
import Testing

@testable import Evergreen

/// What the screens say at the moments that matter, and the small rules behind them.
@MainActor
struct ViewCopyTests {
    // MARK: Asking

    @Test func aFailedQuestionComesBackUnlessSomethingElseWasTyped() {
        #expect(AskBar.field(typed: "", unanswered: "Move my run") == "Move my run")
        #expect(AskBar.field(typed: "What about Sunday", unanswered: "Move my run") == "What about Sunday")
        #expect(AskBar.field(typed: "", unanswered: nil).isEmpty)
    }

    @Test func theExamplesReadAsOpenEnded() {
        #expect(AskBar.examples.allSatisfy { $0.hasSuffix("…") })
    }

    // MARK: Forgetting

    @Test func forgettingEverythingSaysItIsFinalAndWhatStays() {
        let words = MemoryForgetControls.consequence(of: .everything)
        #expect(words.contains("can’t be undone"))
        #expect(words.contains("Your workouts in Apple Health stay."))
        // Everything else that goes (`AppModel.forgetHistory`) is named before the person says yes, also when it is typed.
        for gone in ["workout records (sets and weights)", "past plans", "shoe record"] {
            #expect(words.contains(gone) && PendingMemory.forgetEverything.detail.contains(gone), "\(gone)")
        }
        #expect(MemoryForgetControls.consequence(of: .day("2026-11-21")).contains("can’t be undone"))
    }

    // MARK: Settings

    @Test func theShoeCheckSaysItCanSearchTheWeb() {
        #expect(Automatic.shoes.hint.contains("searches the web"))
        #expect(!Automatic.shoes.hint.contains("No AI"))
        #expect(Automatic.rain.hint.contains("No AI"))
    }

    @Test func theVersionLineHasTheVersionAndTheBuild() throws {
        #expect(AppVersion.label == "\(AppVersion.version) (\(AppVersion.build))")
        #expect(!AppVersion.label.contains("?"))
    }

    // MARK: Days and motion

    @Test func theDaysStartOnMonday() {
        #expect(DayDots.names.count == UserRules.weekdays.count && DayDots.letters.count == UserRules.weekdays.count)
        #expect(DayDots.names.first == Calendar.current.standaloneWeekdaySymbols[1])
        #expect(DayDots.names.last == Calendar.current.standaloneWeekdaySymbols[0])
    }

    @Test func theBuddyHoldsItsBreathUnderReduceMotion() {
        #expect(!Motion.breathes(true))
        #expect(Motion.breathes(false))
    }
}
