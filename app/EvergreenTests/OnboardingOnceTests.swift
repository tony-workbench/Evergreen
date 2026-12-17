import Foundation
import SwiftData
import Testing

@testable import Evergreen

/// The first setup is gone through once.
@MainActor
@Suite struct OnboardingOnceTests {
    /// The app opened on an empty store, as after a first install or when the old store couldn't be opened.
    private func open(_ settings: UserDefaults) throws -> AppModel {
        let schema = Schema([Run.self, ActionRecord.self, LoggedWorkout.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        SuggestionTests.containers.append(container)
        return AppModel(
            context: container.mainContext,
            setup: AppModel.Setup(
                memory: try MemoryEngineTests.engine(), aiKey: AIKey(account: "rig-no-key-\(UUID().uuidString)"), settings: settings,
                health: HealthHistory(), calendar: Fixture.calendar, clock: { Clocks.morning }, calendarSync: RecordingCalendar(),
                healthReader: ScriptedHealth()))
    }

    @Test func onceDoneItNeverShowsAgainEvenOnANewStore() throws {
        let settings = UnitTests.freshSettings()
        let first = try open(settings)
        #expect(!first.onboarded && first.onboardingStep == 0)
        first.completeOnboarding()
        #expect(first.onboarded)
        #expect(try open(settings).onboarded)
        // Another phone, or the app installed anew, starts with it.
        #expect(try !open(UnitTests.freshSettings()).onboarded)
    }

    @Test func leftHalfwayItGoesOnFromTheSamePage() throws {
        let settings = UnitTests.freshSettings()
        try open(settings).onboardingStep = OnboardingView.Step.howYouTrain.rawValue
        let again = try open(settings)
        #expect(!again.onboarded && again.onboardingStep == OnboardingView.Step.howYouTrain.rawValue)
        again.completeOnboarding()
        #expect(again.onboardingStep == 0)
    }

    /// Someone who set the app up before this was kept beside the store.
    @Test func aSetupDoneEarlierCounts() throws {
        let rig = try AppRig()
        #expect(rig.model.onboarded)
        #expect(try open(rig.settings).onboarded)
    }
}
