import Foundation
import Testing

@testable import Evergreen

/// Telling the app's own last write from what the person changed on the Evergreen calendar, one comparison at a time.
struct CalendarEditTests {
    private func entry(_ hour: Int, _ minute: Int = 0, minutes: Double = 40, day: Int = 1, allDay: Bool = false) throws -> CalendarEntry {
        let start = Fixture.at(hour, minute, dayOffset: day)
        let item = PlanItem(id: "run", slot: Slot(start: start, end: start.addingTimeInterval(minutes * 60), activityType: "Running"))
        var entry = try #require(CalendarEntry.entries(.init(plan: [item], calendar: Fixture.calendar)).first)
        entry.isAllDay = allDay
        return entry
    }

    private func compare(
        plan: CalendarEntry, event: CalendarEntry?, written: WrittenEvents, now: Date = Clocks.morning, isSame: Bool = true, others: Bool = false
    ) throws -> CalendarChanges<Int> {
        var existing = event.map { [(id: 1, entry: $0)] } ?? []
        var desired = [plan]
        var last = written
        if others {
            let walk = CalendarEntry.entries(.init(plan: [Fixture.lunchWalk], calendar: Fixture.calendar))
            existing += walk.map { (id: 2, entry: $0) }
            desired += walk
            last = written
        }
        return CalendarChanges(desired: desired, existing: existing, written: last, reading: CalendarReading(now: now, isSameCalendar: isSame))
    }

    private func moved(_ entry: CalendarEntry) -> [CalendarEdit] { [CalendarEdit(item: "run", change: .moved(start: entry.start, end: entry.end))] }

    // MARK: Whose times they are

    @Test func anEventAsTheAppWroteItFollowsThePlan() throws {
        let (old, new) = (try entry(7), try entry(9))
        let changes = try compare(plan: new, event: old, written: WrittenEvents([old]))
        #expect(changes.edits.isEmpty && changes.update == [.init(event: 1, entry: new)])
    }

    @Test func anotherTimeOrLengthIsThePersonsAndIsNeverWrittenOver() throws {
        let plan = try entry(7)
        for mine in [try entry(9), try entry(7, minutes: 60), try entry(9, minutes: 20), try entry(7, day: 3), try entry(7, day: -2)] {
            let changes = try compare(plan: plan, event: mine, written: WrittenEvents([plan]))
            #expect(changes.edits == moved(mine) && changes.isEmpty)
            // Until the plan has it, it is found again at every look; then there is nothing left to do.
            let after = WrittenEvents([plan], after: WrittenEvents([plan]), changes: changes)
            #expect(try compare(plan: plan, event: mine, written: after).edits == moved(mine))
            let taken = try compare(plan: mine, event: mine, written: after)
            #expect(taken.edits.isEmpty && taken.isEmpty)
            #expect(WrittenEvents([mine], after: after, changes: taken).isOwn(mine.span, item: "run"))
        }
    }

    /// The rule itself, over every mix of what the plan has, what was last written and what the event has: times the app
    /// didn't write are reported, and no write to that event carries any other time, also one for new words.
    @Test func noWriteEverCarriesAnotherTimeOverThePersons() throws {
        let times = [try entry(7), try entry(9), try entry(7, minutes: 60), try entry(7, day: 3), try entry(17, minutes: 20)]
        for last in times {
            for plan in times {
                for event in times where event.span != last.span {
                    for (title, notes) in [("Run", plan.notes), ("Run (done)", plan.notes), ("Run", "Other movements")] {
                        let desired = CalendarEntry(key: plan.key, title: title, notes: notes, start: plan.start, end: plan.end)
                        let changes = try compare(plan: desired, event: event, written: WrittenEvents([last]))
                        #expect(changes.update.allSatisfy { $0.entry.start == event.start && $0.entry.end == event.end })
                        #expect(changes.create.isEmpty && changes.delete.isEmpty)
                        #expect(changes.edits == (plan.span == event.span ? [] : moved(event)))
                    }
                }
            }
        }
    }

    /// The app has a change of its own that isn't on the calendar yet: the one made there stands.
    @Test func withBothChangedTheCalendarsStands() throws {
        let (last, plan, mine) = (try entry(7), try entry(9), try entry(17))
        let changes = try compare(plan: plan, event: mine, written: WrittenEvents([last]))
        #expect(changes.edits == moved(mine) && changes.isEmpty)
    }

    @Test func bothChangedToTheSameTimeIsNothingToDo() throws {
        let changes = try compare(plan: try entry(9), event: try entry(9), written: WrittenEvents([try entry(7)]))
        #expect(changes.edits.isEmpty && changes.isEmpty)
    }

    /// The write went through but the app closed before it was noted: its own time isn't taken for the person's.
    @Test func aWriteCutShortIsStillTheAppsOwn() throws {
        let (old, writing, plan) = (try entry(7), try entry(9), try entry(17))
        let write = try compare(plan: writing, event: old, written: WrittenEvents([old]))
        let noted = WrittenEvents([old]).writing(write)
        for event in [old, writing] {
            let changes = try compare(plan: plan, event: event, written: noted)
            #expect(changes.edits.isEmpty && changes.update == [.init(event: 1, entry: plan)])
        }
        // The person's own time is never noted as one the app is writing, also when only the words are written.
        let mine = try entry(12)
        #expect(try compare(plan: plan, event: mine, written: noted).edits == moved(mine))
        let done = CalendarEntry(key: mine.key, title: "Run (done)", notes: mine.notes, start: old.start, end: old.end)
        let words = try compare(plan: done, event: mine, written: WrittenEvents([old]))
        #expect(words.update.first?.entry.title == "Run (done)" && words.update.first?.entry.span == mine.span && words.edits == moved(mine))
        #expect(!WrittenEvents([old]).writing(words).isOwn(mine.span, item: "run"))
    }

    /// Calendar services drop parts of a minute.
    @Test func aFewSecondsAreNoChange() throws {
        let plan = try entry(7)
        var rounded = plan
        rounded.start = plan.start.addingTimeInterval(-20)
        rounded.end = plan.end.addingTimeInterval(30)
        let changes = try compare(plan: plan, event: rounded, written: WrittenEvents([plan]))
        #expect(changes.edits.isEmpty && changes.isEmpty)
    }

    /// An all-day event, or one of several days, gives no time to train at: it is left alone until the plan changes.
    @Test func anAllDayEventIsLeftAloneAndIsNoTime() throws {
        let plan = try entry(7)
        for times in [try entry(0, minutes: 1439, allDay: true), try entry(7, minutes: 3000), try entry(7, minutes: 0)] {
            // The person changes the times only: the event keeps the title the app gave it.
            var odd = plan
            (odd.start, odd.end, odd.isAllDay) = (times.start, times.end, times.isAllDay)
            let left = try compare(plan: plan, event: odd, written: WrittenEvents([plan]))
            #expect(left.edits.isEmpty && left.isEmpty)
            let later = try entry(9)
            let changed = try compare(plan: later, event: odd, written: WrittenEvents([plan]))
            #expect(changed.edits.isEmpty && changed.update == [.init(event: 1, entry: later)])
        }
    }

    /// A copy of the event the person made isn't read as a move of it.
    @Test func ofTwoEventsTheOneTheAppWroteCounts() throws {
        let plan = try entry(7)
        let changes = CalendarChanges(desired: [plan], existing: [(id: 1, entry: try entry(12)), (id: 2, entry: plan)], written: WrittenEvents([plan]))
        #expect(changes.edits.isEmpty && changes.delete == [1] && changes.update.isEmpty)
    }

    /// Nothing is known of the last write: a file from an earlier build without times, or none at all.
    @Test func withNoTimesKnownTheEventsOwnStand() throws {
        let old = try JSONDecoder().decode(WrittenEvents.self, from: Data(#"{"items":{"run":{"title":"Run","notes":"Planned by Evergreen."}}}"#.utf8))
        let mine = try entry(9)
        for written in [old, WrittenEvents()] {
            let changes = try compare(plan: try entry(7), event: mine, written: written)
            #expect(changes.edits == moved(mine) && changes.isEmpty)
        }
    }

    // MARK: Events that are gone

    @Test func aDeletedEventIsCertainOnlyAfterAWhileAndIsNotMadeAgain() throws {
        let plan = try entry(7)
        for (others, wait) in [(true, CalendarEdit.certainAfter), (false, CalendarEdit.certainWhenEmptyAfter)] {
            var written = WrittenEvents([plan])
            let first = try compare(plan: plan, event: nil, written: written, others: others)
            #expect(first.edits.isEmpty && first.missing["run"] == Clocks.morning && !first.create.contains { $0.key == plan.key })
            written = WrittenEvents([plan], after: written, changes: first)
            let soon = try compare(plan: plan, event: nil, written: written, now: Clocks.morning.addingTimeInterval(wait - 1), others: others)
            #expect(soon.edits.isEmpty && !soon.create.contains { $0.key == plan.key })
            let later = try compare(plan: plan, event: nil, written: written, now: Clocks.morning.addingTimeInterval(wait), others: others)
            #expect(later.edits == [CalendarEdit(item: "run", change: .removed)] && !later.create.contains { $0.key == plan.key })
        }
    }

    /// The event was only not read the first time: nothing is remembered against it.
    @Test func anEventThatComesBackWasNotDeleted() throws {
        let plan = try entry(7)
        let gone = try compare(plan: plan, event: nil, written: WrittenEvents([plan]))
        let back = try compare(plan: plan, event: plan, written: WrittenEvents([plan], after: WrittenEvents([plan]), changes: gone))
        #expect(back.edits.isEmpty && back.missing.isEmpty && back.isEmpty)
        #expect(WrittenEvents([plan], after: WrittenEvents([plan]), changes: back).missing == nil)
    }

    @Test func aNewCalendarOrANewTimeInThePlanMakesTheEventAgain() throws {
        let plan = try entry(7)
        #expect(try compare(plan: plan, event: nil, written: WrittenEvents([plan]), isSame: false).create == [plan])
        let later = try entry(9)
        #expect(try compare(plan: later, event: nil, written: WrittenEvents([plan])).create == [later])
        #expect(try compare(plan: plan, event: nil, written: WrittenEvents()).create == [plan])
    }

    /// The phone's clock was set back after the event was missed.
    @Test func aClockSetBackStartsTheWaitAgain() throws {
        let plan = try entry(7)
        let first = try compare(plan: plan, event: nil, written: WrittenEvents([plan]))
        let written = WrittenEvents([plan], after: WrittenEvents([plan]), changes: first)
        let earlier = Clocks.morning.addingTimeInterval(-86_400)
        #expect(try compare(plan: plan, event: nil, written: written, now: earlier).missing["run"] == earlier)
    }

    @Test func aMovedEventIsLookedForAYearBackAndFarAhead() throws {
        let widest = WrittenEvents.widestReading(around: Fixture.storyDay, calendar: Fixture.calendar)
        #expect(widest.contains(Fixture.at(7, dayOffset: -360)) && widest.contains(Fixture.at(7, dayOffset: 1000)))
        // EventKit cuts a reading short at four years.
        let fourYears = try #require(Fixture.calendar.date(byAdding: .year, value: 4, to: widest.start))
        #expect(widest.end < fourYears)
    }
}
