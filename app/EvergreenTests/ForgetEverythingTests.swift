import Foundation
import Testing

@testable import Evergreen

/// "Forget everything" clears every kept trace of the person's history, leaves the rules and settings, and nothing that
/// was still being worked out writes it back.
@MainActor
struct ForgetEverythingTests {
    private let thursday = "2026-11-19"

    @Test func everyKeptTraceGoesAndTheSettingsStay() async throws {
        let rig = try AppRig()
        let model = rig.model
        try rig.plan(.run, id: "ahead", day: 1, hour: 7)
        model.record(
            AgentAction(
                id: "add-past", kind: .addWorkout, planItemId: "past", before: nil,
                after: Slot(start: Fixture.at(7), end: Fixture.at(7, 30), activityType: "Running"), reason: "", createdAt: Fixture.at(6)))
        model.store.logWorkout(
            Workout(
                id: "kept", activityType: "TraditionalStrengthTraining", start: Fixture.at(8), end: Fixture.at(8, 20),
                effort: nil, avgHeartRate: nil, source: .health))
        model.save()
        await model.doneAnotherWay(day: thursday)
        model.placeMemory.remember("Library", at: Coordinate(latitude: 40, longitude: -100))
        for key in KeptHistory.settingsKeys { rig.settings.set("something", forKey: key) }
        for key in [UserRules.storeKey, Automatic.rain.rawValue, "google_calendar_connected"] { rig.settings.set("stays", forKey: key) }
        #expect(!model.loggedWorkouts.isEmpty && model.workoutLog.didHomeSession(on: thursday))
        let before = model.forgetGeneration

        await model.forget(.everything)

        #expect(model.forgetGeneration == before + 1)
        #expect(KeptHistory.settingsKeys.filter { rig.settings.object(forKey: $0) != nil } == [])
        for key in [UserRules.storeKey, Automatic.rain.rawValue, "google_calendar_connected"] { #expect(rig.settings.string(forKey: key) == "stays", "\(key)") }
        #expect(model.workoutLog == WorkoutLog() && model.store.workoutLog(importing: rig.settings) == WorkoutLog())
        #expect(model.loggedWorkouts.isEmpty && model.placeMemory.found.isEmpty && model.activity.allSatisfy { !$0.contains(thursday) })
        // What is over is gone; what is still ahead stays on the plan and on the calendar.
        #expect(model.appliedActions.compactMap(\.planItemId) == ["ahead"] && model.plan.map(\.id) == ["ahead"])
        #expect(rig.calendar.event(for: "ahead") != nil)
    }

    @Test func theChecksForgetWhatTheySaidAndSaw() async throws {
        let rig = try TriggerRig(store: MemoryTriggerStore(), workouts: [TriggerRig.run(km: 500, day: 20)])
        await rig.center.checkRain(now: TriggerRig.evening, mayAsk: false)
        await rig.center.setShoes(startedOn: TriggerRig.date(1, 0), name: "Old", now: TriggerRig.evening)
        #expect(!rig.notices.sent.isEmpty && rig.center.shoeLog != nil)
        let said = try #require(rig.notices.ids.first)
        rig.center.forgetHistory()
        #expect(rig.center.shoeLog == nil && rig.center.rainAsks.isEmpty && !NotifiedLedger(store: rig.store).contains(said))
        #expect(TriggerCenter.historyKeys.allSatisfy { rig.store.data(for: $0) == nil })
    }

    /// The week being filled in when the person forgets everything stays empty, and the AI's choices aren't kept.
    @Test func aWeekStillBeingFilledInDoesNotComeBack() async throws {
        let rig = try AppRig()
        let model = rig.model
        model.userRules.isOn = true
        await model.refreshHomeWeek()
        #expect(model.homeWeek != nil && !model.homeWeekContent.isEmpty)
        let filling = Task { await model.fillHomeWeek() }
        await Task.yield()
        model.forgetHistory()
        await filling.value
        #expect(model.homeWeek == nil && model.homeWeekContent.isEmpty && rig.settings.object(forKey: AppModel.aiPicksKey) == nil)
    }

    /// Memory worked out before "Forget" is refused after it.
    @Test func aLateMemoryUpdateIsRefused() async throws {
        let engine = try MemoryEngineTests.engine()
        let input = MemoryEngineTests.jordan()
        await engine.sync(input)
        #expect(await engine.write("memoryTable", personaKey: "jordan", [:], since: 0).isOK)
        #expect(await engine.forget(.everything, personaKey: "jordan", generation: 1))
        let late = await engine.write("memoryTable", personaKey: "jordan", [:], since: 0)
        #expect(!late.isOK && late["error"]?["code"]?.string == "forgotten")
        #expect(await engine.write("memoryTable", personaKey: "jordan", [:], since: 1).isOK)
        let old = EngineMemory(engine: engine, personaKey: "jordan", timeZone: Fixture.timeZone, generation: 0)
        #expect(await old.apply(day: "2026-11-18", answer: [], now: input.now) == nil)
    }
}
