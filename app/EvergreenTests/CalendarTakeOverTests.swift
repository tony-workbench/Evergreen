import Foundation
import Testing

@testable import Evergreen

/// What the person changes on an Evergreen event in the Calendar app, through the app as a whole: the plan follows, the
/// old time is never written back, and a reading that failed or came up short changes nothing.
@MainActor
struct CalendarTakeOverTests {
    static func rigWithARun(day: Int = 1) throws -> (rig: AppRig, run: PlanItem) {
        let rig = try AppRig()
        rig.wireTriggers()
        return (rig, try rig.plan(.run, id: "the-run", day: day, hour: 7))
    }

    private func moves(_ model: AppModel) -> [AgentAction] { model.appliedActions.filter { $0.kind == .move } }

    // MARK: Times

    @Test func aNewTimeAndLengthAreTakenOverAndNeverWrittenBack() async throws {
        let (rig, run) = try Self.rigWithARun()
        let model = rig.model
        let later = run.slot.start.addingTimeInterval(3 * 3600)
        rig.calendar.drag(run.id, to: later, minutes: 50)
        rig.calendar.onChange?()
        try await rig.wait("the new time") { model.plan.first?.slot.start == later }

        let slot = try #require(model.plan.first?.slot)
        #expect(slot.end == later.addingTimeInterval(50 * 60) && slot.activityType == "Running")
        #expect(moves(model).map(\.reason) == [AppModel.calendarReason] && moves(model).first?.before == run.slot)
        for _ in 0..<3 { await model.tick() }
        model.save()
        #expect(rig.calendar.event(for: run.id)?.start == later && rig.calendar.event(for: run.id)?.end == slot.end)
        #expect(rig.calendar.updated.isEmpty && rig.calendar.created.count == 1 && rig.calendar.deleted.isEmpty && moves(model).count == 1)

        // Undo here is the person's newer word: the event goes back with it, and isn't read as a change of theirs.
        model.undo(try #require(moves(model).first))
        await model.tick()
        #expect(model.plan.map(\.slot) == [run.slot] && rig.calendar.event(for: run.id)?.start == run.slot.start && moves(model).count == 1)
    }

    /// A run stretched to an hour is a long run to the app, so its event gets that name, once. The write leaves the
    /// person's times as they are.
    @Test func aRunStretchedToAnHourIsRenamedAndKeepsThePersonsTimes() async throws {
        let (rig, run) = try Self.rigWithARun()
        let later = run.slot.start.addingTimeInterval(3 * 3600)
        rig.calendar.drag(run.id, to: later, minutes: 60)
        for _ in 0..<3 { await rig.model.tick() }
        rig.model.save()
        let written = rig.calendar.updated
        #expect(written.map(\.title) == ["Long run"])
        #expect(written.allSatisfy { $0.start == later && $0.end == later.addingTimeInterval(3600) })
        #expect(rig.calendar.event(for: run.id)?.start == later && rig.calendar.event(for: run.id)?.end == later.addingTimeInterval(3600))
        #expect(rig.model.plan.map(\.slot.start) == [later] && moves(rig.model).count == 1 && rig.calendar.created.count == 1)
    }

    @Test func aNameThePersonTypedStaysWhenTheyStretchTheRunToAnHour() async throws {
        let (rig, run) = try Self.rigWithARun()
        let later = run.slot.start.addingTimeInterval(3 * 3600)
        rig.calendar.rename(run.id, title: "Run with Sam")
        rig.calendar.drag(run.id, to: later, minutes: 60)
        for _ in 0..<3 { await rig.model.tick() }
        #expect(rig.model.plan.map(\.slot.minutes) == [60] && rig.calendar.updated.isEmpty)
        #expect(rig.calendar.event(for: run.id)?.title == "Run with Sam" && rig.calendar.event(for: run.id)?.start == later)
    }

    /// The app's own writes are never read back as the person's.
    @Test func theAppsOwnMoveIsNotTakenForThePersons() async throws {
        let (rig, run) = try Self.rigWithARun()
        for hours in [2.0, 5, 1] {
            rig.model.move(try #require(rig.model.plan.first), to: run.slot.start.addingTimeInterval(hours * 3600))
            await rig.model.tick()
        }
        #expect(moves(rig.model).allSatisfy { $0.reason == AppModel.pickedReason } && moves(rig.model).count == 3)
        #expect(rig.calendar.event(for: run.id)?.start == run.slot.start.addingTimeInterval(3600))
    }

    /// A move made in the app couldn't be written, and meanwhile the person moved the event: theirs stands, and the app's
    /// own stays in the feed.
    @Test func aChangeThereStandsOverOneWaitingHere() async throws {
        let (rig, run) = try Self.rigWithARun()
        let model = rig.model
        rig.calendar.failsToWrite = true
        model.move(run, to: run.slot.start.addingTimeInterval(3600))
        #expect(model.calendarProblem != nil && rig.calendar.event(for: run.id)?.start == run.slot.start)
        let theirs = run.slot.start.addingTimeInterval(5 * 3600)
        rig.calendar.drag(run.id, to: theirs)
        rig.calendar.failsToWrite = false
        await model.tick()
        #expect(model.plan.map(\.slot.start) == [theirs] && rig.calendar.event(for: run.id)?.start == theirs)
        #expect(moves(model).map(\.reason) == [AppModel.pickedReason, AppModel.calendarReason] && rig.calendar.updated.isEmpty)
    }

    @Test func movedOntoAMeetingItStaysThereAndIsNotAskedAbout() async throws {
        let (rig, run) = try Self.rigWithARun()
        let model = rig.model
        let at = run.slot.start.addingTimeInterval(4 * 3600)
        rig.calendar.meetings = [Busy(start: at, end: at.addingTimeInterval(3600))]
        rig.calendar.drag(run.id, to: at)
        await model.tick()
        await model.tick()
        #expect(model.plan.map(\.slot.start) == [at] && model.openClash == nil && rig.notices.sent.isEmpty)
        #expect(rig.calendar.event(for: run.id)?.start == at)
        // A meeting that comes there afterwards is a new one.
        let later = Busy(start: at.addingTimeInterval(600), end: at.addingTimeInterval(2400))
        let clash = try await MeetingMoveTests.question(rig, with: rig.calendar.meetings + [later])
        #expect(clash.meetings == [later] && model.plan.map(\.slot.start) == [at])
    }

    /// The person moves the workout off a meeting themselves: they aren't asked about the meeting any more.
    @Test func movedOffAMeetingThereItIsNotAskedAbout() async throws {
        let (rig, run) = try Self.rigWithARun()
        rig.calendar.meetings = [Busy(start: run.slot.start, end: run.slot.end)]
        rig.calendar.drag(run.id, to: run.slot.start.addingTimeInterval(2 * 3600))
        await rig.model.tick()
        #expect(rig.model.openClash == nil && rig.notices.sent.isEmpty && moves(rig.model).count == 1)
    }

    @Test(arguments: [3, 30, 400]) func movedToAnotherDayThePlanFollows(days: Int) async throws {
        let (rig, run) = try Self.rigWithARun()
        let day = try #require(Fixture.calendar.date(byAdding: .day, value: days, to: run.slot.start))
        rig.calendar.drag(run.id, to: day)
        await rig.model.tick()
        await rig.model.tick()
        #expect(rig.model.plan.map(\.slot.start) == [day] && rig.calendar.event(for: run.id)?.start == day)
        #expect(rig.calendar.events.count == 1 && rig.calendar.created.count == 1 && rig.calendar.updated.isEmpty && rig.calendar.deleted.isEmpty)
    }

    /// Moved to a day gone by, the workout is no longer ahead. Yesterday's stays a day on the plan, as every workout does; the event stays where the person put it.
    @Test(arguments: [(-1, 1), (-9, 0)]) func movedIntoThePastItIsNoLongerAhead(days: Int, left: Int) async throws {
        let (rig, run) = try Self.rigWithARun()
        let model = rig.model
        let past = Fixture.at(7, dayOffset: days)
        rig.calendar.drag(run.id, to: past)
        await model.tick()
        await model.tick()
        #expect(model.plan.count == left && model.nextWorkout == nil && moves(model).first?.after?.start == past)
        #expect(rig.calendar.event(for: run.id)?.start == past && rig.calendar.events.count == 1 && rig.calendar.created.count == 1)
        #expect(model.calendarRemovals.isEmpty, "it was moved, not deleted")
        model.undo(try #require(moves(model).first))
        #expect(model.plan.map(\.slot) == [run.slot])
    }

    /// Earlier today: the time the person trained, say.
    @Test func movedToEarlierTodayItIsTakenOver() async throws {
        let (rig, run) = try Self.rigWithARun()
        rig.calendar.drag(run.id, to: Fixture.at(6))
        await rig.model.tick()
        #expect(rig.model.plan.map(\.slot.start) == [Fixture.at(6)] && rig.model.openClash == nil && rig.calendar.updated.isEmpty)
    }

    // MARK: Deleted

    @Test func aDeletedEventTakesTheWorkoutOffThePlanAndPutItBackBringsItBack() async throws {
        let (rig, run) = try Self.rigWithARun()
        let model = rig.model
        try rig.plan(.walk, id: "a-walk", day: 2, hour: 12)
        rig.calendar.delete(run.id)
        await model.tick()
        // Not certain yet: still on the plan, and not put back on the calendar either.
        #expect(model.plan.count == 2 && rig.calendar.event(for: run.id) == nil && model.store.missingOnCalendar == [run.id])

        rig.clock.now += CalendarEdit.certainAfter
        await model.tick()
        await model.tick()
        #expect(model.plan.map(\.id) == ["a-walk"] && rig.calendar.event(for: run.id) == nil && model.store.missingOnCalendar.isEmpty)
        let removal = try #require(model.openRemovals.first)
        #expect(model.openRemovals.count == 1 && removal.id == run.id && CalendarRemoval.all(in: rig.settings) == [removal])

        await model.putBack(removal)
        #expect(model.plan.map(\.slot).contains(run.slot) && rig.calendar.event(for: run.id)?.start == run.slot.start)
        #expect(model.openRemovals.isEmpty && CalendarRemoval.all(in: rig.settings).isEmpty)
        await model.tick()
        #expect(model.plan.count == 2 && rig.calendar.events.count == 2)
    }

    /// With the only event gone the calendar may just be loading, so it takes longer to be certain.
    @Test func theOnlyEventDeletedTakesLonger() async throws {
        let (rig, run) = try Self.rigWithARun()
        rig.calendar.delete(run.id)
        await rig.model.tick()
        rig.clock.now += CalendarEdit.certainAfter
        await rig.model.tick()
        #expect(rig.model.plan.count == 1)
        rig.clock.now += CalendarEdit.certainWhenEmptyAfter
        await rig.model.tick()
        #expect(rig.model.plan.isEmpty && rig.calendar.created.count == 1)
        rig.model.dismissRemoval(try #require(rig.model.openRemovals.first))
        #expect(rig.model.openRemovals.isEmpty && rig.model.plan.isEmpty)
    }

    /// A workout added from a suggestion comes back as added, so it isn't suggested beside itself.
    @Test func putBackKeepsTheSuggestionAnswered() async throws {
        let rig = try AppRig()
        rig.wireTriggers()
        let model = rig.model
        try await model.loadWeekPlan()
        let session = try #require(model.topSuggestion)
        await model.accept(session)
        let item = try #require(model.plan.first { $0.id == session.id })
        rig.calendar.delete(item.id)
        await model.tick()
        rig.clock.now += CalendarEdit.certainWhenEmptyAfter
        await model.tick()
        #expect(!model.plan.contains { $0.id == item.id } && model.suggestionState(session) == .open)
        await model.putBack(try #require(model.openRemovals.first))
        #expect(model.plan.contains { $0.id == item.id } && model.suggestionState(session) == .added)
    }

    // MARK: Readings that can't be trusted

    @Test func aFailedReadingChangesNothing() async throws {
        let (rig, run) = try Self.rigWithARun()
        rig.calendar.failsToWrite = true
        for _ in 0..<3 {
            rig.clock.now += 600
            await rig.model.tick()
        }
        #expect(rig.model.plan.map(\.slot) == [run.slot] && moves(rig.model).isEmpty && rig.model.store.missingOnCalendar.isEmpty)
        rig.calendar.failsToWrite = false
        await rig.model.tick()
        #expect(rig.model.plan.map(\.slot) == [run.slot] && rig.calendar.events.count == 1 && rig.calendar.created.count == 1)
    }

    /// A reading that gives only some of the events: the others come back, and nothing was changed or made twice.
    @Test func aPartialReadingIsNoDeletion() async throws {
        let (rig, run) = try Self.rigWithARun()
        try rig.plan(.walk, id: "a-walk", day: 2, hour: 12)
        for unread: Set<String> in [[run.id], [run.id, "a-walk"]] {
            rig.calendar.unread = unread
            await rig.model.tick()
            #expect(rig.model.plan.count == 2 && rig.calendar.created.count == 2 && rig.model.store.missingOnCalendar == unread)
            rig.calendar.unread = []
            rig.clock.now += CalendarEdit.certainWhenEmptyAfter * 2
            await rig.model.tick()
            #expect(rig.model.plan.count == 2 && rig.calendar.events.count == 2 && rig.model.store.missingOnCalendar.isEmpty)
        }
        #expect(rig.model.calendarRemovals.isEmpty && rig.calendar.deleted.isEmpty)
    }

    /// The calendar itself is gone (another account, or the person deleted it): the plan stays and goes on the new one.
    @Test func aNewCalendarIsFilledFromThePlan() async throws {
        let (rig, run) = try Self.rigWithARun()
        rig.calendar.isReplaced = true
        await rig.model.tick()
        #expect(rig.model.plan.map(\.slot) == [run.slot] && rig.calendar.event(for: run.id)?.start == run.slot.start && rig.model.calendarRemovals.isEmpty)
    }

    @Test func withCalendarAccessTurnedOffThePlanStays() async throws {
        let (rig, run) = try Self.rigWithARun()
        rig.calendar.access = .off
        await rig.model.tick()
        rig.clock.now += 3600
        await rig.model.tick()
        #expect(rig.model.plan.map(\.slot) == [run.slot] && rig.model.calendarRemovals.isEmpty)
    }

    /// Once its time is over it can't be put back, and nothing of it is kept.
    @Test func aDeletedWorkoutIsForgottenWhenItsTimeIsOver() async throws {
        let (rig, run) = try Self.rigWithARun()
        rig.calendar.delete(run.id)
        await rig.model.tick()
        rig.clock.now += CalendarEdit.certainWhenEmptyAfter
        await rig.model.tick()
        #expect(rig.model.openRemovals.count == 1)
        rig.clock.now = run.slot.end.addingTimeInterval(60)
        #expect(rig.model.openRemovals.isEmpty)
        rig.model.forgetPastRemovals()
        #expect(rig.model.calendarRemovals.isEmpty && rig.settings.object(forKey: CalendarRemoval.key) == nil)
    }

    @Test func forgetEverythingClearsWhatWasSaidOfDeletedWorkouts() async throws {
        let (rig, run) = try Self.rigWithARun()
        rig.calendar.delete(run.id)
        await rig.model.tick()
        rig.clock.now += CalendarEdit.certainWhenEmptyAfter
        await rig.model.tick()
        #expect(!rig.model.calendarRemovals.isEmpty)
        rig.model.forgetHistory()
        #expect(rig.model.calendarRemovals.isEmpty && rig.settings.object(forKey: CalendarRemoval.key) == nil)
    }
}
