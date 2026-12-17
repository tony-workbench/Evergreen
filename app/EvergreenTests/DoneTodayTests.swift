import Foundation
import Testing

@testable import Evergreen

/// Once today's strength is done, nothing offers it again: whichever way it was done, and wherever a suggestion shows.
/// Taking it back brings the suggestion back; other workouts and other days are left alone.
/// Thursday 19 November 2026, 9:00 in Los Angeles; the session is suggested for noon.
@MainActor
struct DoneTodayTests {
    private let thursday = "2026-11-19", friday = "2026-11-20"

    enum Way: CaseIterable { case workoutPage, anotherWay, reminder, appleHealth }

    /// Rules on and the week planned: a strength session is suggested at noon, today and on each day at home after it.
    private func weekSuggested() async throws -> AppRig {
        let rig = try AppRig(.init(history: AppRig.runs(days: 0, before: Clocks.morning)))
        rig.model.userRules.isOn = true
        rig.model.writeStrength = { _, _ in false }
        await rig.model.loadHomeWeek()
        await rig.model.planIfPossible()
        try #require(rig.model.topSuggestion?.after?.start == Fixture.at(12))
        return rig
    }

    private func train(_ way: Way, _ rig: AppRig) async throws {
        switch way {
        case .workoutPage:
            let progress = try #require(await rig.model.workoutToday().progress)
            rig.clock.now = Fixture.at(9, 25)
            await rig.model.finishWorkout(progress, pain: nil, feeling: nil)
        case .anotherWay: await rig.model.doneAnotherWay()
        case .reminder: await rig.model.handleWorkoutAction(.alreadyDone, day: thursday)
        case .appleHealth: await readHealth([Fixture.workout("gym", at: Fixture.at(7), minutes: 40, type: "TraditionalStrengthTraining")], rig)
        }
    }

    private func readHealth(_ workouts: [Workout], _ rig: AppRig) async {
        rig.health.willReturn(HealthHistory(workouts: workouts, days: [], readAt: rig.clock.now))
        await rig.model.refreshHealth()
    }

    private func days(_ slots: [Slot]) -> [String] { slots.map { LocalTime($0.start, in: Fixture.timeZone).day } }
    private func suggestedDays(_ rig: AppRig) -> [String] { days(rig.model.openSuggestions.compactMap(\.after)) }
    private func whatAskReads(_ rig: AppRig, _ tool: String = "suggested_week") async throws -> String {
        try await #require(PlanTalk.tools(rig.model).first { $0.name == tool }).run([:]).text
    }

    // MARK: Nothing offers it again

    @Test(arguments: Way.allCases) func noPlaceOffersTodaysStrengthOnceItIsDone(way: Way) async throws {
        let rig = try await weekSuggested()
        let before = suggestedDays(rig)
        #expect(before.first == thursday && before.count > 2)
        #expect(try await whatAskReads(rig).contains("Strength, Thursday"))

        try await train(way, rig)

        // Today's hero, the week's blocks, the count on "Add all" and what Ask reads.
        #expect(suggestedDays(rig) == Array(before.dropFirst()))
        #expect(rig.model.topSuggestion?.after?.start == Fixture.at(12, dayOffset: 1), "the next real suggestion comes up")
        #expect(try await !whatAskReads(rig).contains("Strength, Thursday"))
        // The reminders and a late press on the lock screen.
        #expect(!rig.model.homeReminders().contains { $0.day == thursday })
        await rig.model.handleWorkoutAction(.later, day: thursday)
        #expect(!rig.model.homeReminders().contains { $0.day == thursday })
        // "Add all" adds the other days only.
        await rig.model.acceptAll()
        #expect(days(rig.model.plan.map(\.slot)).sorted() == Array(before.dropFirst()))
    }

    @Test(arguments: Way.allCases) func askKnowsTodaysWorkoutAsDoneAndNotAsComing(way: Way) async throws {
        let rig = try await weekSuggested()
        #expect(try await whatAskReads(rig, "workout_movements").contains("- Thursday: "))
        try await train(way, rig)
        for tool in ["suggested_week", "workout_movements"] {
            let read = try await whatAskReads(rig, tool)
            #expect(!read.contains("- Thursday: ") && read.contains("Today's strength workout is done"))
            #expect(read.contains("Friday"), "the next one is still coming")
        }
    }

    @Test func askNamesWhatWasDoneOnTheWorkoutPage() async throws {
        let rig = try await weekSuggested()
        var progress = try #require(await rig.model.workoutToday().progress)
        let first = try #require(progress.content.items.first)
        progress.results = [WorkoutResult(movementId: first.movementId, sets: [first.low])]
        await rig.model.finishWorkout(progress, pain: nil, feeling: nil)
        let name = try #require(rig.model.movement(first.movementId)?.name)
        #expect(try await whatAskReads(rig, "workout_movements").contains("Today's strength workout is done: \(name)."))
    }

    @Test(arguments: Way.allCases) func aWeekPlannedAgainTheSameDayHoldsNoneForToday(way: Way) async throws {
        let rig = try await weekSuggested()
        let before = suggestedDays(rig)
        try await train(way, rig)
        rig.model.askWithoutModel = true
        await rig.model.askEvergreen("plan my week")
        #expect(days(try #require(rig.model.weekPlan).sessions.compactMap(\.after)) == Array(before.dropFirst()))
        #expect(rig.model.homeFocusToday != nil, "Today still says that it is done")
    }

    @Test func oneOnThePlanDoneAtAnotherTimeIsNotSuggestedAgain() async throws {
        let rig = try await weekSuggested()
        rig.model.addToPlan(try #require(rig.model.topSuggestion))
        rig.clock.now = Fixture.at(10, 30)
        await readHealth([Fixture.workout("gym", at: Fixture.at(9, 45), minutes: 30, type: "TraditionalStrengthTraining")], rig)
        await rig.model.planIfPossible(fresh: true)
        #expect(!suggestedDays(rig).contains(thursday))
        #expect(days(rig.model.plan.map(\.slot)) == [thursday])
    }

    // MARK: What stays

    @Test func takingItBackBringsTheSuggestionBackAlsoAfterANewWeek() async throws {
        let rig = try await weekSuggested()
        let before = suggestedDays(rig)
        await rig.model.doneAnotherWay()
        await rig.model.undoDoneAnotherWay()
        #expect(suggestedDays(rig) == before)
        await rig.model.doneAnotherWay()
        await rig.model.planIfPossible(fresh: true)
        #expect(suggestedDays(rig) == Array(before.dropFirst()))
        await rig.model.undoDoneAnotherWay()
        #expect(suggestedDays(rig) == before)
    }

    @Test func aWorkoutDeletedInAppleHealthBringsTheSuggestionBack() async throws {
        let rig = try await weekSuggested()
        let before = suggestedDays(rig)
        try await train(.appleHealth, rig)
        await rig.model.planIfPossible(fresh: true)
        #expect(suggestedDays(rig) == Array(before.dropFirst()))
        await readHealth([], rig)
        #expect(suggestedDays(rig) == before)
    }

    @Test func aRunTheSameDayIsStillSuggestedAndCanBeAdded() async throws {
        let rig = try await weekSuggested()
        await rig.model.doneAnotherWay()
        let run = SuggestionTests.session("Running", days: 0, id: "wk-run", hour: 18)
        #expect(rig.model.suggestionState(run) == .open)
        rig.model.addToPlan(run)
        #expect(rig.model.plan.map(\.id) == ["wk-run"])
        // And the other way round: a run done today leaves the strength session where it was.
        let runner = try await weekSuggested()
        await readHealth([Fixture.workout("run", at: Fixture.at(7), minutes: 40, type: "Running")], runner)
        #expect(suggestedDays(runner).first == thursday)
    }

    @Test func aSecondWorkoutThePersonAsksForGoesOnThePlan() async throws {
        let rig = try await weekSuggested()
        await rig.model.doneAnotherWay()
        rig.model.askWithoutModel = true
        await rig.model.askEvergreen("Find me 30 minutes for yoga tonight")
        #expect(rig.model.placement?.result.proposed.map(\.activity) == [.yoga])
        await rig.model.confirmPlacement()
        #expect(rig.model.plan.map { ActivityKind(healthType: $0.slot.activityType) } == [.yoga])
        #expect(days(rig.model.plan.map(\.slot)) == [thursday])
    }

    @Test func theDayEndsAtMidnight() async throws {
        let rig = try await weekSuggested()
        await rig.model.doneAnotherWay()
        rig.clock.now = Fixture.at(23, 59)
        #expect(suggestedDays(rig).first == friday)
        rig.clock.now = Fixture.at(0, 1, dayOffset: 1)
        #expect(rig.model.topSuggestion?.after?.start == Fixture.at(12, dayOffset: 1), "yesterday's workout doesn't count for today")
    }

    @Test func aDayWithAClockChangeIsStillOneDay() throws {
        // Clocks go back at 2:00 on Sunday 1 November: the day has 25 hours.
        let early = Fixture.at(0, 30, dayOffset: -18)
        let rig = try AppRig(now: early)
        let sunday = SuggestionTests.session("TraditionalStrengthTraining", days: 0, id: "wk-sunday", hour: 23, now: early)
        let monday = SuggestionTests.session("TraditionalStrengthTraining", days: 1, id: "wk-monday", hour: 0, now: early)
        rig.model.workoutLog.markDoneAnotherWay(rig.model.todayISO)
        #expect(rig.model.suggestionState(sunday) != .open)
        #expect(rig.model.suggestionState(monday) == .open)
    }
}
