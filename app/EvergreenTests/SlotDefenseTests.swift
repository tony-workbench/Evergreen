import Foundation
import Testing

@testable import Evergreen

/// Slot defense in the stand-in: a busy time that lands on an upcoming workout
/// is asked about, with the nearest free time, or a shorter one, to move to.
struct SlotDefenseTests {
    let agent = StandInAgent()
    let elliptical = Fixture.fridayElliptical

    private func tick(
        busy: [Busy], plan: [PlanItem]? = nil, undone: [AgentAction] = [],
        kept: Set<String> = [], now: Date = Fixture.at(9)
    ) -> TickResponse {
        agent.tick(
            Fixture.snapshot(
                now: now, plan: plan ?? [elliptical], undone: undone, kept: kept, busy: busy
            ))
    }

    private func slot(_ start: Date, _ end: Date) -> Slot {
        Slot(start: start, end: end, activityType: "Elliptical")
    }

    @Test func aMeetingOffersTheTimeRightAfter() throws {
        let meeting = Fixture.busy(Fixture.at(7, 15, dayOffset: 1), Fixture.at(8, 15, dayOffset: 1))
        let response = tick(busy: [meeting])

        let clash = try #require(response.clashes.first)
        #expect(response.clashes.count == 1)
        #expect(clash.item == "plan-elliptical" && clash.slot == elliptical.slot && clash.meetings == [meeting])
        #expect(clash.proposed == slot(Fixture.at(8, 15, dayOffset: 1), Fixture.at(8, 40, dayOffset: 1)))
    }

    @Test func whenAfterIsTakenItOffersRightBefore() throws {
        let response = tick(busy: [
            Fixture.busy(Fixture.at(7, 15, dayOffset: 1), Fixture.at(8, 15, dayOffset: 1)),
            Fixture.busy(Fixture.at(8, 15, dayOffset: 1), Fixture.at(9, 30, dayOffset: 1)),
        ])

        #expect(response.clashes.first?.proposed == slot(Fixture.at(6, 50, dayOffset: 1), Fixture.at(7, 15, dayOffset: 1)))
    }

    @Test func whenNothingFitsAtFullLengthItOffersAShorterOne() throws {
        let response = tick(busy: [
            Fixture.busy(Fixture.at(6, 40, dayOffset: 1), Fixture.at(8, 15, dayOffset: 1)),
            Fixture.busy(Fixture.at(8, 30, dayOffset: 1), Fixture.at(9, 30, dayOffset: 1)),
        ])

        #expect(response.clashes.first?.proposed == slot(Fixture.at(8, 15, dayOffset: 1), Fixture.at(8, 30, dayOffset: 1)))
    }

    /// It is still asked about: the person may keep it or pick a time further away.
    @Test func whenNothingNearbyIsFreeItOffersNoTime() throws {
        let clash = try #require(tick(busy: [Fixture.busy(Fixture.at(6, dayOffset: 1), Fixture.at(10, dayOffset: 1))]).clashes.first)

        #expect(clash.proposed == nil && !MeetingClash.hasTime(clash.offer))
    }

    @Test func itDoesntOfferAnotherWorkoutsTime() throws {
        let strength = PlanItem(
            id: "plan-strength",
            slot: Slot(start: Fixture.at(8, 15, dayOffset: 1), end: Fixture.at(8, 45, dayOffset: 1), activityType: "Strength")
        )
        let response = tick(
            busy: [Fixture.busy(Fixture.at(7, 15, dayOffset: 1), Fixture.at(8, 15, dayOffset: 1))],
            plan: [elliptical, strength]
        )

        #expect(response.clashes.first?.proposed == slot(Fixture.at(8, 45, dayOffset: 1), Fixture.at(9, 10, dayOffset: 1)))
    }

    @Test func busyTimesThatDontOverlapChangeNothing() throws {
        let response = tick(busy: [Fixture.busy(Fixture.at(9, dayOffset: 1), Fixture.at(10, dayOffset: 1))])

        #expect(response.clashes.isEmpty)
    }

    @Test func aWorkoutAlreadyUnderwayIsNotAskedAbout() throws {
        // The 12:00 walk with a meeting on it, checked at 12:10: too late to defend.
        let response = tick(
            busy: [Fixture.busy(Fixture.at(11, 45), Fixture.at(12, 45))],
            plan: [Fixture.lunchWalk], now: Fixture.at(12, 10)
        )

        #expect(response.clashes.isEmpty)
    }

    @Test func aMeetingKeptIsNotAskedAboutUntilItOrTheWorkoutHasAnotherTime() throws {
        let meeting = Fixture.busy(Fixture.at(7, 15, dayOffset: 1), Fixture.at(8, 15, dayOffset: 1))
        let clash = try #require(tick(busy: [meeting]).clashes.first)
        let kept = Set(clash.keys)
        #expect(tick(busy: [meeting], kept: kept).clashes.isEmpty)

        // Longer, or later: another meeting to the rules.
        for changed in [
            Fixture.busy(meeting.start, meeting.end.addingTimeInterval(900)),
            Fixture.busy(meeting.start.addingTimeInterval(300), meeting.end),
        ] {
            #expect(tick(busy: [changed], kept: kept).clashes.count == 1)
        }
        var moved = elliptical
        moved.slot = slot(Fixture.at(7, 45, dayOffset: 1), Fixture.at(8, 10, dayOffset: 1))
        #expect(tick(busy: [meeting], plan: [moved], kept: kept).clashes.count == 1)
    }

    /// One question for a workout, however many meetings are on it; one more later asks again, about that one.
    @Test func severalMeetingsAreOneQuestion() throws {
        let first = Fixture.busy(Fixture.at(7, 15, dayOffset: 1), Fixture.at(7, 40, dayOffset: 1))
        let second = Fixture.busy(Fixture.at(7, 45, dayOffset: 1), Fixture.at(8, 15, dayOffset: 1))
        let clash = try #require(tick(busy: [second, first]).clashes.first)
        #expect(clash.meetings == [first, second] && clash.keys.count == 2)
        #expect(clash.proposed == slot(Fixture.at(8, 15, dayOffset: 1), Fixture.at(8, 40, dayOffset: 1)))
        #expect(tick(busy: [first, second], kept: Set(clash.keys)).clashes.isEmpty)
        let third = Fixture.busy(Fixture.at(7, 50, dayOffset: 1), Fixture.at(8, 0, dayOffset: 1))
        #expect(tick(busy: [first, second, third], kept: Set(clash.keys)).clashes.first?.meetings == [third])
    }

    /// Two workouts are never offered the same free time.
    @Test func twoClashesAreOfferedTwoTimes() throws {
        let walk = PlanItem(id: "walk", slot: Slot(start: Fixture.at(8, 0, dayOffset: 1), end: Fixture.at(8, 20, dayOffset: 1), activityType: "Walking"))
        let clashes = tick(busy: [Fixture.busy(Fixture.at(7, 15, dayOffset: 1), Fixture.at(8, 30, dayOffset: 1))], plan: [elliptical, walk]).clashes
        let times = clashes.compactMap(\.proposed)
        #expect(clashes.count == 2 && times.count == 2)
        #expect(times[safe: 0].map { first in times[safe: 1].map { first.end <= $0.start || $0.end <= first.start } == true } == true)
    }

    /// An earlier build moved the workout by itself and the person took that back: that is "Keep it".
    @Test func aMoveAnEarlierBuildMadeAndThePersonUndidIsNotAskedAbout() throws {
        let meeting = Fixture.busy(Fixture.at(7, 15, dayOffset: 1), Fixture.at(8, 15, dayOffset: 1))
        let undone = AgentAction(
            id: OperationID("defend-plan-elliptical-\(Int(meeting.start.timeIntervalSince1970))"), kind: .move, planItemId: "plan-elliptical",
            before: elliptical.slot, after: nil, reason: "", createdAt: Fixture.at(8))
        #expect(tick(busy: [meeting], undone: [undone]).clashes.isEmpty)
        var moved = elliptical
        moved.slot = slot(Fixture.at(7, 45, dayOffset: 1), Fixture.at(8, 10, dayOffset: 1))
        #expect(tick(busy: [meeting], plan: [moved], undone: [undone]).clashes.count == 1)
    }

    /// The offer says which clash and which time a yes is for, and nothing of the meeting is kept with the day's answer.
    @Test func anOfferIsForOneTimeAndTheAnswerKeepsNoMeeting() throws {
        let clash = try #require(tick(busy: [Fixture.busy(Fixture.at(7, 15, dayOffset: 1), Fixture.at(8, 15, dayOffset: 1))]).clashes.first)
        let other = MeetingClash(item: clash.item, slot: clash.slot, meetings: clash.meetings, proposed: nil)
        #expect(clash.id == other.id && clash.offer != other.offer)
        #expect(MeetingClash.id(ofOffer: clash.offer) == clash.id && MeetingClash.id(ofOffer: other.offer) == clash.id)

        let kept = try JSONEncoder.contract.encode(TickResponse(clashes: [clash], completions: []))
        #expect(String(decoding: kept, as: UTF8.self) == #"{"completions":[]}"#)
        // An answer an earlier build kept still reads.
        let old = try JSONDecoder.contract.decode(TickResponse.self, from: Data(#"{"actions":[],"completions":[]}"#.utf8))
        #expect(old == TickResponse(completions: []))
    }
}
