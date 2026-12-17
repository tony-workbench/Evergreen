import Foundation
import Testing

@testable import Evergreen

/// What "Confirm" and "Add" come to when something changed since the preview was made: a new meeting, a time that is over,
/// a calendar that can't be written. And that an older reading never replaces a newer one.
@MainActor
struct PlacementOutcomeTests {
    /// Tomorrow's 7:00 run on the plan, and a preview of it at 10:00.
    private func previewed() async throws -> (rig: AppRig, run: PlanItem, at: Date) {
        let rig = try AppRig()
        let run = try rig.plan(.run, id: "the-run", day: 1, hour: 7)
        let at = run.slot.start.addingTimeInterval(3 * 3600)
        await rig.model.dragWorkout(run, to: at)
        _ = try #require(rig.model.placement)
        return (rig, run, at)
    }

    @Test func aPreviewStillGoodIsWritten() async throws {
        let (rig, _, at) = try await previewed()
        #expect(await rig.model.confirmPlacement() == .written)
        #expect(rig.model.placement == nil && rig.model.placementProblem == nil && rig.model.plan.map(\.slot.start) == [at])
    }

    @Test func aMeetingMadeSinceThePreviewStopsItAndShowsANewOne() async throws {
        let (rig, run, at) = try await previewed()
        rig.calendar.meetings = [Busy(start: at, end: at.addingTimeInterval(3600))]
        #expect(await rig.model.confirmPlacement() == .timeTaken)
        #expect(rig.model.plan.map(\.slot) == [run.slot] && rig.model.placement != nil)
        #expect(rig.model.placementProblem == PlacementOutcome.timeTaken.words)
        rig.model.cancelPlacement()
        #expect(rig.model.placementProblem == nil)
    }

    // MARK: What happens while the calendar is read

    @Test func aPreviewClosedMeanwhileIsLeftClosed() async throws {
        let (rig, run, _) = try await previewed()
        let model = rig.model
        rig.calendar.whileReading = { model.cancelPlacement() }
        #expect(await model.confirmPlacement() == .dismissed)
        #expect(model.placement == nil && model.placementProblem == nil && model.plan.map(\.slot) == [run.slot])
    }

    @Test func aPreviewThatCameInsteadIsNotWrittenByTheTapOnTheOther() async throws {
        let (rig, run, at) = try await previewed()
        let model = rig.model
        rig.calendar.whileReading = { await model.dragWorkout(run, to: at.addingTimeInterval(3600)) }
        #expect(await model.confirmPlacement() == .replaced)
        rig.calendar.whileReading = nil
        #expect(model.placementProblem == PlacementOutcome.replaced.words && model.plan.map(\.slot) == [run.slot])
        // The one on screen now is confirmed by a tap of its own.
        #expect(await model.confirmPlacement() == .written)
        #expect(model.plan.map(\.slot.start) == [at.addingTimeInterval(3600)])
    }

    /// A preview made before the calendar could be read is looked at again once it can.
    @Test func turningTheCalendarOnRenewsThePreview() async throws {
        let rig = try AppRig(.init(calendarAccess: .notAsked))
        let run = try rig.plan(.run, id: "the-run", day: 1, hour: 7)
        let at = run.slot.start.addingTimeInterval(3 * 3600)
        rig.calendar.meetings = [Busy(start: at, end: at.addingTimeInterval(3600))]
        await rig.model.refreshBusy()
        await rig.model.dragWorkout(run, to: at)
        let before = try #require(rig.model.placement)
        await rig.model.requestCalendarAccess()
        #expect(rig.model.busyNow == rig.calendar.meetings)
        #expect(rig.model.placement != nil && rig.model.placement != before)
    }

    // MARK: Adding

    @Test func addingWithoutAnEngineSaysHowThatWriteWent() async throws {
        let rig = try AppRig()
        let model = rig.model
        try await model.loadWeekPlan()
        let session = try #require(model.topSuggestion)
        // An older write failed; the one that follows says how it went itself.
        #expect(!model.write([]) && model.lastWrite == .failed)
        model.addToPlan(session)
        #expect(model.lastWrite == .written && model.plan.contains { $0.id == session.id })
        model.addToPlan(session)
        #expect(model.lastWrite == .failed, "added already")
    }

    @Test func aGroupNamesTheDaysThatWereNotAdded() async throws {
        let rig = try AppRig()
        let model = rig.model
        try await model.loadWeekPlan()
        // The day's memory update runs behind the first week and may read the calendar again: wait for it, so the reading
        // held below is the one for the first add. Both suggestions are added at their own free times, beside the swim.
        await model.memoryTask?.value
        let two = Array(model.openSuggestions.prefix(2))
        try #require(two.count == 2)
        let swim = try rig.plan(.swim, id: "the-swim", day: 1, hour: 15)
        // A preview comes up while the first is being added: it waits for its answer, so the second isn't tried.
        rig.calendar.whileReading = {
            rig.calendar.whileReading = nil
            await model.dragWorkout(swim, to: swim.slot.start.addingTimeInterval(3600))
        }
        await model.accept(all: two)
        let day = SuggestionWords.weekday(try #require(two[safe: 1]?.after).start, Fixture.calendar)
        #expect(model.placement != nil && !model.plan.contains { $0.id == two[safe: 1]?.id })
        #expect(model.placementProblem?.contains("Not added yet: \(day)") == true)
        // With nothing in the way both are on the plan, and nothing is said.
        model.cancelPlacement()
        await model.accept(all: two)
        #expect(two.allSatisfy { session in model.plan.contains { $0.id == session.id } } && model.placementProblem == nil)
    }

    /// "Add all" names the days it left out, whether it added others or none.
    @Test func addAllNamesTheDaysThatWereNotAdded() async throws {
        let rig = try AppRig()
        let model = rig.model
        try await model.loadWeekPlan()
        await model.memoryTask?.value
        let open = model.openSuggestions
        try #require(open.count >= 2)
        func notAdded(_ sessions: ArraySlice<WeekPlan.Session>) -> String {
            let days = sessions.compactMap(\.after).map { SuggestionWords.weekday($0.start, Fixture.calendar) }
            return "Not added yet: \(days.formatted(.list(type: .and)))"
        }
        // A session the planner no longer has can't be placed.
        let planned = model.plannedSessions
        model.plannedSessions = []
        await model.acceptAll()
        #expect(model.plan.isEmpty && model.placementProblem?.contains(notAdded(open[...])) == true)

        // A calendar that can't be written is said along with the days.
        rig.calendar.failsToWrite = true
        model.plannedSessions = planned.filter { $0.id.text == open[safe: 0]?.id }
        await model.acceptAll()
        #expect(model.plan.map(\.id) == [open[safe: 0]?.id] && model.placementProblem?.contains(notAdded(open.dropFirst())) == true)
        let unsaved = try #require(PlacementOutcome.partlyWritten.words)
        #expect(model.placementProblem?.hasPrefix(unsaved) == true)
    }

    @Test func aWorkoutTakenOffSinceThePreviewIsNotPutBack() async throws {
        let (rig, run, _) = try await previewed()
        rig.model.store.takeOff(run)
        rig.model.save()
        #expect(await rig.model.confirmPlacement() == .timeTaken)
        #expect(rig.model.plan.isEmpty)
    }

    @Test func aTimeThatIsOverIsNotWritten() async throws {
        let (rig, run, at) = try await previewed()
        rig.clock.now = at.addingTimeInterval(60)
        #expect(await rig.model.confirmPlacement() == .timePassed)
        #expect(rig.model.placementProblem == PlacementOutcome.timePassed.words && rig.model.plan.first?.slot.start != at)
        #expect(rig.model.plan.allSatisfy { $0.slot == run.slot })
    }

    @Test func aSuggestionWhoseTimeIsOverIsNotAdded() async throws {
        let rig = try AppRig()
        let model = rig.model
        try await model.loadWeekPlan()
        let session = try #require(model.topSuggestion)
        let start = try #require(session.after?.start)
        rig.clock.now = start.addingTimeInterval(60)
        #expect(await model.accept(session) == .timePassed)
        #expect(!model.plan.contains { $0.id == session.id } && model.placementProblem != nil)
    }

    @Test func aCalendarThatCannotBeWrittenIsSaidUntilItCan() async throws {
        let rig = try AppRig()
        let model = rig.model
        try await model.loadWeekPlan()
        let session = try #require(model.topSuggestion)
        rig.calendar.failsToWrite = true
        #expect(await model.accept(session) == .partlyWritten)
        #expect(model.plan.contains { $0.id == session.id } && rig.calendar.events.isEmpty)
        #expect(model.calendarProblem != nil && model.placementProblem != nil)
        rig.calendar.failsToWrite = false
        model.save()
        #expect(rig.calendar.events.count == 1 && model.calendarProblem == nil)
    }

    @Test func withNothingToWriteNothingIsSaidToBeWritten() throws {
        let rig = try AppRig()
        #expect(!rig.model.write([]))
        #expect(rig.model.plan.isEmpty && rig.model.lastWrite == .failed)
    }

    @Test func theSameEventIsUpdatedTheNextDay() async throws {
        let rig = try AppRig()
        try rig.plan(.run, id: "the-run", day: 2, hour: 7)
        let key = try #require(rig.calendar.event(for: "the-run")).key
        rig.clock.now = Fixture.at(9, 0, dayOffset: 1)
        #expect(rig.model.refreshDay())
        rig.model.save()
        #expect(rig.calendar.created.count == 1 && rig.calendar.deleted.isEmpty && rig.calendar.events.map(\.key) == [key])
    }

    // MARK: Older readings

    @MainActor private final class Gate { var isOpen = false }

    @Test func aReadingThatANewerOneOvertookChangesNothing() async throws {
        let rig = try AppRig()
        let gate = Gate()
        let calendar = rig.calendar
        let old = Busy(start: Fixture.at(12), end: Fixture.at(13))
        let new = Busy(start: Fixture.at(15), end: Fixture.at(16))
        calendar.meetings = [old]
        // Every reading of the old calendar is slow.
        calendar.whileReading = {
            guard calendar.meetings == [old] else { return }
            while !gate.isOpen { try? await Task.sleep(for: .milliseconds(5)) }
        }
        let slow = Task { await rig.model.refreshBusy() }
        try await Task.sleep(for: .milliseconds(50))
        calendar.meetings = [new]
        #expect(await rig.model.refreshBusy() == [new])
        gate.isOpen = true
        #expect(await slow.value == [old], "its caller gets what it read")
        #expect(rig.model.busyNow == [new])
    }

    @Test func timeGoogleWasTooFullToReadIsNotPlannedAsFree() throws {
        let rig = try AppRig()
        let day = Fixture.storyDay
        var events = GoogleCalendar.Events()
        #expect(events.unread(from: day, calendar: Fixture.calendar).isEmpty)
        events.unreadFrom = Fixture.at(12, 0, dayOffset: 3)
        let unread = events.unread(from: day, calendar: Fixture.calendar)
        #expect(unread.count == 1 && unread.first?.start == Fixture.at(12, 0, dayOffset: 3))
        rig.model.unreadBusy = unread
        #expect(rig.model.busyNow.isEmpty && rig.model.busyForPlanning == unread)
    }
}
