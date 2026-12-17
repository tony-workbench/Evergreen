import Foundation
import Testing

@testable import Evergreen

/// How the plan becomes Evergreen calendar events, and what a sync
/// creates, moves and deletes. EventKit itself is checked on the phone.
struct CalendarSyncTests {
    private let eveningWalk = PlanItem(
        id: "evening-walk",
        slot: Slot(start: Fixture.at(18, 30), end: Fixture.at(18, 45), activityType: "Walking")
    )

    private func entries(_ plan: [PlanItem]) -> [CalendarEntry] {
        CalendarEntry.entries(.init(plan: plan, calendar: Fixture.calendar))
    }

    // MARK: Entries

    /// The day isn't in the key: with it every event would be deleted and made again each day.
    @Test func eachPlanItemIsKeyedByItsIdAlone() {
        let keys = entries([Fixture.lunchWalk, eveningWalk]).map(\.key.absoluteString)

        #expect(
            keys == [
                "evergreen://plan/plan-walk",
                "evergreen://plan/evening-walk",
            ])
    }

    @Test func theTitleIsTheActivity() {
        #expect(entries([Fixture.lunchWalk, Fixture.fridayElliptical]).map(\.title) == ["Walk", "Elliptical"])
    }

    @Test func notesSayOnlyThatEvergreenPlannedIt() throws {
        let entry = try #require(entries([eveningWalk]).first)

        // Only that: the reason stays in the app, and nothing about the person is written into the calendar.
        #expect(entry.notes == "Planned by Evergreen.")
        #expect(entry.start == Fixture.at(18, 30))
        #expect(entry.end == Fixture.at(18, 45))
    }

    // MARK: Changes

    @Test func missingEventsAreCreated() {
        let changes = CalendarChanges<Int>(desired: entries([Fixture.lunchWalk, eveningWalk]), existing: [])

        #expect(changes.create.map(\.title) == ["Walk", "Walk"])
        #expect(changes.update.isEmpty)
        #expect(changes.delete.isEmpty)
    }

    @Test func matchingEventsAreLeftAlone() {
        let current = entries([Fixture.lunchWalk, eveningWalk])
        let changes = CalendarChanges(desired: current, existing: current.enumerated().map { (id: $0.offset, entry: $0.element) })

        #expect(changes.isEmpty)
    }

    @Test func aMovedItemUpdatesItsEvent() throws {
        let before = try #require(entries([eveningWalk]).first)
        var moved = eveningWalk
        moved.slot = Slot(start: Fixture.at(20, 30), end: Fixture.at(20, 45), activityType: "Walking")
        let after = try #require(entries([moved]).first)

        let changes = CalendarChanges(desired: [after], existing: [(id: 7, entry: before)], written: WrittenEvents([before]))

        #expect(changes.update == [.init(event: 7, entry: after)])
        #expect(changes.create.isEmpty)
        #expect(changes.delete.isEmpty)
    }

    @Test func aWorkoutTakenOffThePlanDeletesItsEvent() {
        let current = entries([Fixture.lunchWalk, eveningWalk])
        let changes = CalendarChanges(
            desired: entries([Fixture.lunchWalk]),
            existing: current.enumerated().map { (id: $0.offset, entry: $0.element) }
        )

        #expect(changes.delete == [1])
        #expect(changes.create.isEmpty)
        #expect(changes.update.isEmpty)
    }

    @Test func aDuplicateEventIsDeleted() {
        let walk = entries([Fixture.lunchWalk])
        let changes = CalendarChanges(desired: walk, existing: (walk + walk).enumerated().map { (id: $0.offset, entry: $0.element) })

        #expect(changes.delete == [1])
        #expect(changes.create.isEmpty)
    }

    // MARK: What the person changed in the Calendar app

    private func changed(_ entry: CalendarEntry, title: String? = nil, notes: String? = nil, start: Date? = nil) -> CalendarEntry {
        CalendarEntry(key: entry.key, title: title ?? entry.title, notes: notes ?? entry.notes, start: start ?? entry.start, end: entry.end)
    }

    @Test func wordsThePersonTypedOnAnEventStay() throws {
        let walk = try #require(entries([eveningWalk]).first)
        let written = WrittenEvents([walk])
        let mine = changed(walk, title: "Walk with Sam", notes: "Bring water")
        #expect(CalendarChanges(desired: [walk], existing: [(id: 1, entry: mine)], written: written).isEmpty)

        // The plan moves it: only the time is written.
        let moved = changed(walk, start: Fixture.at(18, 40))
        let changes = CalendarChanges(desired: [moved], existing: [(id: 1, entry: mine)], written: written)
        #expect(changes.update == [.init(event: 1, entry: changed(mine, start: Fixture.at(18, 40)))])
        #expect(changes.create.isEmpty && changes.delete.isEmpty)
    }

    @Test func aFieldThePlanChangedIsWrittenAndTheOtherStays() throws {
        let walk = try #require(entries([eveningWalk]).first)
        let mine = changed(walk, title: "My walk", notes: "Bring water")
        let done = changed(walk, title: "Walk (done)")
        let changes = CalendarChanges(desired: [done], existing: [(id: 1, entry: mine)], written: WrittenEvents([walk]))
        #expect(changes.update == [.init(event: 1, entry: changed(mine, title: "Walk (done)"))])
    }

    @Test func whatWasWrittenIsKeptAndDropsWhatIsNoLongerPlanned() throws {
        let file = URL.temporaryDirectory.appending(path: "written-\(UUID().uuidString).json")
        defer { WrittenEvents.remove(file) }
        #expect(try WrittenEvents.load(from: file) == WrittenEvents())
        let both = WrittenEvents(entries([Fixture.lunchWalk, eveningWalk]))
        try both.save(to: file)
        #expect(try WrittenEvents.load(from: file) == both && both.items.count == 2)
        #expect(Set(WrittenEvents(entries([eveningWalk])).items.keys) == ["evening-walk"])
    }

    /// Only a missing or damaged file is empty. One locked with the phone stops the write before the calendar is touched.
    @Test func aLockedFileStopsTheWriteAndADamagedOneIsEmpty() async throws {
        let file = URL.temporaryDirectory.appending(path: "written-\(UUID().uuidString).json")
        defer { WrittenEvents.remove(file) }
        let path = file.path(percentEncoded: false)
        try WrittenEvents(entries([eveningWalk])).save(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: path)
        #expect(throws: CalendarSyncError.locked) { try WrittenEvents.load(from: file) }
        #expect(
            await EventWriter(writtenFile: file).sync(entries([eveningWalk]), from: Fixture.storyDay, days: CalendarSync.window)
                == CalendarReport(write: .failed), "nothing is read as the person's change")

        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: path)
        #expect(try WrittenEvents.load(from: file).items.count == 1)
        try Data("not json".utf8).write(to: file)
        #expect(try WrittenEvents.load(from: file) == WrittenEvents())
    }

    // MARK: How far the calendar is read back

    @Test func theCalendarIsReadBackAsFarAsTheLastEventPlannedOrWritten() throws {
        let day = Fixture.storyDay
        func end(_ written: WrittenEvents, _ entries: [CalendarEntry]) -> Date {
            written.readEnd(for: entries, from: day, days: CalendarSync.window, calendar: Fixture.calendar)
        }
        func run(inDays days: Int) -> [CalendarEntry] {
            entries([PlanItem(id: "run", slot: Slot(start: Fixture.at(7, dayOffset: days), end: Fixture.at(8, dayOffset: days), activityType: "Running"))])
        }
        #expect(end(WrittenEvents(), run(inDays: 2)) == Fixture.at(0, dayOffset: CalendarSync.window))
        #expect(end(WrittenEvents(), run(inDays: 35)) == Fixture.at(8, dayOffset: 35))
        #expect(end(WrittenEvents(run(inDays: 35)), []) == Fixture.at(8, dayOffset: 35))
        // EventKit reads at most four years at once.
        let fourYears = try #require(Fixture.calendar.date(byAdding: .year, value: 4, to: day))
        #expect(end(WrittenEvents(), run(inDays: 2000)) < fourYears)
        // A file from an earlier build has no last end.
        let old = try JSONDecoder().decode(WrittenEvents.self, from: Data(#"{"items":{"run":{"title":"Run","notes":""}}}"#.utf8))
        #expect(old.items.count == 1 && end(old, []) == Fixture.at(0, dayOffset: CalendarSync.window))
    }

    /// Earlier builds put the day in the key. Such an event is changed in place, with its key, so nothing doubles.
    @Test func anEventWithTheDayInItsKeyIsTakenOver() throws {
        let walk = try #require(entries([Fixture.lunchWalk]).first)
        let dated = try #require(URL(string: "evergreen://plan/2026-11-18/plan-walk"))
        let old = CalendarEntry(key: dated, title: walk.title, notes: walk.notes, start: walk.start, end: walk.end)
        let changes = CalendarChanges(desired: [walk], existing: [(id: 3, entry: old), (id: 4, entry: walk)])

        #expect(changes.update == [.init(event: 3, entry: walk)])
        #expect(changes.delete == [4] && changes.create.isEmpty)
    }

    /// Events written before the rename from Tracker++ are still the app's own: a sync takes them over.
    @Test func anEventFromBeforeTheRenameIsTakenOver() throws {
        let walk = try #require(entries([Fixture.lunchWalk]).first)
        let oldKey = try #require(URL(string: "trackerplusplus://plan/2026-11-19/plan-walk"))
        #expect(CalendarEntry.isAppKey(oldKey))
        #expect(!CalendarEntry.isAppKey(URL(string: "https://example.com")))

        let old = CalendarEntry(key: oldKey, title: walk.title, notes: walk.notes, start: walk.start, end: walk.end)
        let changes = CalendarChanges(desired: [walk], existing: [(id: 7, entry: old)])

        #expect(changes.update == [.init(event: 7, entry: walk)])
        #expect(changes.delete.isEmpty && changes.create.isEmpty)
    }
}
