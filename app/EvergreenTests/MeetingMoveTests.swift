import Foundation
import Testing

@testable import Evergreen

/// A meeting lands on a planned workout, through the app as a whole: the calendar says it changed, the app looks again,
/// asks once, and moves the workout only on a yes.
@MainActor
struct MeetingMoveTests {
    /// Tomorrow's 7:00 run on the plan, and a meeting from 6:45 to 7:45 that lands on it.
    static func rigWithARun() async throws -> (rig: AppRig, run: PlanItem, meeting: Busy) {
        let rig = try AppRig()
        rig.wireTriggers()
        let run = try rig.plan(.run, id: "the-run", day: 1, hour: 7)
        await rig.model.tick()
        #expect(rig.model.plan.first?.slot == run.slot && rig.notices.sent.isEmpty && rig.model.openClash == nil)
        let meeting = Busy(start: run.slot.start.addingTimeInterval(-15 * 60), end: run.slot.start.addingTimeInterval(45 * 60))
        return (rig, run, meeting)
    }

    /// The same, with the meeting there and asked about.
    static func rigWithAClash() async throws -> (rig: AppRig, run: PlanItem, meeting: Busy, clash: MeetingClash) {
        let (rig, run, meeting) = try await rigWithARun()
        let clash = try await question(rig, with: [meeting])
        try await rig.wait("its notification") { rig.notices.sent.count == 1 }
        return (rig, run, meeting, clash)
    }

    /// The question once the calendar holds `meetings`. A tick already on its way may answer in place of this one.
    static func question(_ rig: AppRig, with meetings: [Busy]) async throws -> MeetingClash {
        rig.calendar.meetings = meetings
        await rig.model.tick()
        try await rig.wait("the question") { rig.model.openClash?.meetings.allSatisfy(meetings.contains) == true }
        return try #require(rig.model.openClash)
    }

    static func moves(_ model: AppModel) -> [AgentAction] {
        model.appliedActions.filter { $0.planItemId == "the-run" && ($0.kind == .move || $0.kind == .shrink) }
    }

    private func isUnmoved(_ rig: AppRig, _ run: PlanItem) -> Bool {
        Self.moves(rig.model).isEmpty && rig.model.plan.map(\.slot) == [run.slot] && rig.calendar.event(for: run.id)?.start == run.slot.start
            && rig.calendar.updated.isEmpty
    }

    // MARK: Asking

    @Test func aMeetingOnAWorkoutIsAskedAboutOnceAndMovesNothing() async throws {
        let (rig, run, meeting) = try await Self.rigWithARun()
        let model = rig.model
        rig.calendar.meetings = [meeting]
        rig.calendar.onChange?()
        try await rig.wait("the question") { model.openClash != nil && !rig.notices.sent.isEmpty }

        let clash = try #require(model.openClash)
        #expect(clash.slot == run.slot && clash.meetings == [meeting])
        #expect(clash.proposed == Slot(start: meeting.end, end: meeting.end.addingTimeInterval(40 * 60), activityType: "Running"))
        #expect(isUnmoved(rig, run) && model.heroAction == nil)

        // However often it looks, in front or in the background: one question, and nothing moves without an answer.
        for _ in 0..<3 { await model.tick() }
        await model.checkTriggers(foreground: false)
        #expect(model.openClash == clash && isUnmoved(rig, run))
        #expect(rig.notices.ids == [TriggerCenter.clashPrefix + clash.offer])
    }

    @Test func aClashThatGoesAwayIsNoLongerAsked() async throws {
        let (rig, run, _, _) = try await Self.rigWithAClash()
        rig.calendar.meetings = []
        await rig.model.tick()
        #expect(rig.model.openClash == nil && isUnmoved(rig, run))
    }

    @Test func aWorkoutThatHasBegunIsNoLongerAsked() async throws {
        let (rig, run, _, _) = try await Self.rigWithAClash()
        rig.clock.now = run.slot.start.addingTimeInterval(60)
        #expect(rig.model.openClash == nil)
    }

    // MARK: Yes

    @Test func aYesMovesItAndUndoPutsItBackForGood() async throws {
        let (rig, run, meeting, clash) = try await Self.rigWithAClash()
        let model = rig.model
        await model.moveOffMeeting(clash)

        let move = try #require(Self.moves(model).first)
        #expect(Self.moves(model).count == 1 && move.kind == .move && move.isOffAMeeting && move.before == run.slot && move.after == clash.proposed)
        #expect(model.plan.map(\.slot.start) == [meeting.end] && model.heroAction?.id == move.id && model.clashNote == nil)
        #expect(rig.calendar.event(for: "the-run")?.start == meeting.end && rig.calendar.events.count == 1)
        await model.tick()
        #expect(model.openClash == nil && Self.moves(model).count == 1)

        // Undo: back on the meeting, and not asked about again.
        model.undo(move)
        await model.tick()
        await model.tick()
        #expect(model.plan.map(\.slot) == [run.slot] && model.openClash == nil && model.isUndone(move))
        #expect(rig.calendar.event(for: "the-run")?.start == run.slot.start && rig.notices.sent.count == 1)

        // The meeting changes: asked again, and a second yes works like the first.
        let next = try await Self.question(rig, with: [Busy(start: meeting.start, end: meeting.end.addingTimeInterval(900))])
        await model.moveOffMeeting(next)
        #expect(model.plan.map(\.slot.start) == [meeting.end.addingTimeInterval(900)] && Self.moves(model).count == 2)
    }

    @Test func aYesToAShorterTimeMakesItShorter() async throws {
        let (rig, run, _) = try await Self.rigWithARun()
        let start = run.slot.start
        // 20 minutes are free after the first meeting, and nothing before it.
        let clash = try await Self.question(
            rig,
            with: [
                Busy(start: start.addingTimeInterval(-2 * 3600), end: start.addingTimeInterval(1800)),
                Busy(start: start.addingTimeInterval(50 * 60), end: start.addingTimeInterval(4 * 3600)),
            ])
        #expect(clash.proposed?.minutes == 20)
        await rig.model.moveOffMeeting(clash)
        #expect(Self.moves(rig.model).map(\.kind) == [.shrink] && rig.model.plan.map(\.slot) == [clash.proposed])
    }

    /// The yes was to a time that isn't there any more: nothing moves, and the new time is asked about.
    @Test func aYesToATimeTakenSinceMovesNothing() async throws {
        let (rig, run, meeting, clash) = try await Self.rigWithAClash()
        rig.calendar.meetings.append(Busy(start: meeting.end, end: meeting.end.addingTimeInterval(1800)))
        await rig.model.moveOffMeeting(clash)
        #expect(isUnmoved(rig, run) && rig.model.clashNote != nil)
        let next = try #require(rig.model.openClash)
        #expect(next.proposed != nil && next.proposed != clash.proposed)
        await rig.model.moveOffMeeting(next)
        #expect(Self.moves(rig.model).count == 1 && rig.model.clashNote == nil)
    }

    @Test func aYesWhenTheMeetingIsGoneMovesNothing() async throws {
        let (rig, run, _, clash) = try await Self.rigWithAClash()
        rig.calendar.meetings = []
        await rig.model.moveOffMeeting(clash)
        #expect(isUnmoved(rig, run) && rig.model.openClash == nil && rig.model.clashNote != nil)
    }

    @Test func aYesWithNoCalendarToLookAtMovesNothing() async throws {
        let (rig, _, _, clash) = try await Self.rigWithAClash()
        rig.calendar.access = .off
        await rig.model.moveOffMeeting(clash)
        #expect(Self.moves(rig.model).isEmpty && rig.model.clashNote != nil)
    }

    /// The person moved the workout in the Calendar app just before the yes: their time stands.
    @Test func aYesToAWorkoutMovedMeanwhileMovesNothing() async throws {
        let (rig, run, _, clash) = try await Self.rigWithAClash()
        let theirs = run.slot.start.addingTimeInterval(6 * 3600)
        rig.calendar.drag(run.id, to: theirs)
        await rig.model.moveOffMeeting(clash)
        #expect(rig.model.plan.map(\.slot.start) == [theirs] && !Self.moves(rig.model).contains(where: \.isOffAMeeting) && rig.model.clashNote != nil)
    }

    // MARK: Keep it

    @Test func keepItSticksUntilTheMeetingOrTheWorkoutChanges() async throws {
        let (rig, run, meeting, clash) = try await Self.rigWithAClash()
        let model = rig.model
        await model.keepOnMeeting(clash)
        for _ in 0..<3 { await model.tick() }
        #expect(model.openClash == nil && isUnmoved(rig, run) && rig.notices.sent.count == 1)

        let next = try await Self.question(rig, with: [Busy(start: meeting.start, end: meeting.end.addingTimeInterval(900))])
        await model.keepOnMeeting(next)
        await model.tick()
        #expect(model.openClash == nil)
        // The first meeting's old time again is what was kept before.
        rig.calendar.meetings = [meeting]
        await model.tick()
        #expect(model.openClash == nil && isUnmoved(rig, run))
    }

    /// A time the person picks stands, meeting or not; a meeting that comes there later is asked about.
    @Test func aTimeThePersonPickedOnAMeetingIsNotAskedAbout() async throws {
        let (rig, run, _) = try await Self.rigWithARun()
        let at = run.slot.start.addingTimeInterval(3 * 3600)
        rig.calendar.meetings = [Busy(start: at, end: at.addingTimeInterval(3600))]
        rig.model.move(run, to: at)
        await rig.model.tick()
        await rig.model.tick()
        #expect(rig.model.openClash == nil && rig.model.plan.map(\.slot.start) == [at])
        let later = Busy(start: at.addingTimeInterval(300), end: at.addingTimeInterval(900))
        let clash = try await Self.question(rig, with: rig.calendar.meetings + [later])
        #expect(clash.meetings == [later])
    }

    // MARK: From the notification

    @Test func theNotificationsButtonsAnswerIt() async throws {
        let (rig, run, _, clash) = try await Self.rigWithAClash()
        let model = rig.model
        // Another time than the one the notification named is not a yes.
        await model.answerClash(.move, offer: clash.id + ">1-2")
        #expect(isUnmoved(rig, run) && model.openClash == clash && model.clashNote != nil)
        await model.answerClash(.keep, offer: clash.offer)
        await model.tick()
        #expect(isUnmoved(rig, run) && model.openClash == nil)

        let (other, _, meeting, offered) = try await Self.rigWithAClash()
        // The app was started by the button: nothing is in memory yet.
        other.model.clashes = []
        await other.model.answerClash(.move, offer: offered.offer)
        #expect(other.model.plan.map(\.slot.start) == [meeting.end])
    }

    // MARK: The switch

    @Test func withAskingOffNothingIsAskedAndNothingMoves() async throws {
        let (rig, run, meeting) = try await Self.rigWithARun()
        let model = rig.model
        // What an earlier build kept: the same key, off.
        rig.settings.set(false, forKey: "auto_meetings")
        rig.calendar.meetings = [meeting]
        await model.tick()
        #expect(model.openClash == nil && isUnmoved(rig, run) && rig.notices.sent.isEmpty)

        // On in an earlier build moved it; now it only asks.
        rig.settings.set(true, forKey: "auto_meetings")
        _ = try await Self.question(rig, with: [meeting])
        #expect(isUnmoved(rig, run))
        // Off again takes the question away.
        rig.settings.set(false, forKey: Automatic.meetings.rawValue)
        await model.tick()
        #expect(model.openClash == nil)
    }

    #if DEBUG
        /// The debug start `-uiTest clash`, which the UI tests use.
        @Test func theClashSeedAsksOnToday() async throws {
            let model = UITestSeed.make(.clash).model
            // The seed looks by itself; a second look from here would only race with that one.
            for _ in 0..<1000 where model.openClash == nil { try await Task.sleep(for: .milliseconds(20)) }
            let clash = try #require(model.openClash)
            #expect(clash.proposed?.start == clash.meetings.first?.end && model.plan.map(\.slot) == [clash.slot])
        }

        /// The debug start `-uiTest landing`, which the walkthrough is recorded on: the question comes only after the first "Add".
        @Test func theLandingSeedPutsAMeetingOnTheFirstWorkoutAdded() async throws {
            let model = UITestSeed.make(.landing).model
            #expect(model.plan.isEmpty && model.openClash == nil)
            let slot = Date().addingTimeInterval(ClockUnits.hour)
            model.record(
                AgentAction(
                    id: "added", kind: .addWorkout, planItemId: "added",
                    after: Slot(start: slot, end: slot.addingTimeInterval(1800), activityType: "Running"), reason: "", createdAt: Date()))
            await UITestSeed.landMeeting(on: model, after: .zero)
            let clash = try #require(model.openClash)
            #expect(model.plan.map(\.slot) == [clash.slot] && clash.meetings.count == 1)
        }

        @Test func aSeedWithItsCalendarOnOffersOnlyFreeDryTime() async throws {
            let off = UITestSeed.make(.rain, calendarOn: false).model
            #expect(!off.calendarWasChecked && off.busyNow.isEmpty)
            let model = UITestSeed.make(.rain, calendarOn: true).model
            #expect(model.calendarWasChecked)
            await model.triggers.checkAll(now: Date(), mayAsk: true)
            let window = try #require(model.triggers.rainAsks.first?.dryWindow)
            #expect(!model.busyNow.contains { $0.start < window.end && $0.end > window.start })
        }
    #endif

    // MARK: The other ways a workout moves

    /// Rain found on it moves nothing by itself either, in front or in the background.
    @Test func aRainCheckMovesNothingByItself() async throws {
        let rig = try AppRig()
        let run = try rig.plan(.run, id: "the-run", day: 1, hour: 7)
        rig.wireTriggers(wetDay: run.slot.start)
        await rig.model.checkTriggers(foreground: true)
        await rig.model.checkTriggers(foreground: false)
        #expect(!rig.model.triggers.rainAsks.isEmpty && isUnmoved(rig, run))
    }
}
