import Foundation
import Security
import SwiftData
import Testing
import os

@testable import Evergreen

/// What the app does when it starts on a store that was used before: on the same calendar, days later, or while the
/// phone is still locked. Each test has a store file of its own.
@MainActor
struct ReopenedStoreTests {
    /// One phone: its store file, its settings and its calendar, which stay when the app is closed and opened.
    @MainActor private final class Phone {
        let folder = URL.temporaryDirectory.appending(path: "reopened-\(UUID().uuidString)")
        let settings = UnitTests.freshSettings()
        let calendar = RecordingCalendar()
        let clock = TestClock(Clocks.morning)
        var aiKey = AIKey(account: "rig-no-key-\(UUID().uuidString)")
        var url: URL { folder.appending(path: "Evergreen.store") }

        init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }

        func open(locked: Bool = false) throws -> AppModel {
            let opened = Storage.open(at: url, unlocked: !locked)
            SuggestionTests.containers.append(opened.container)
            let clock = clock
            let url = url
            let model = AppModel(
                context: opened.container.mainContext,
                setup: AppModel.Setup(
                    memory: try MemoryEngineTests.engine(), aiKey: aiKey, settings: settings, health: HealthHistory(),
                    calendar: Fixture.calendar, clock: { clock.now }, calendarSync: calendar, healthReader: ScriptedHealth(),
                    isStandIn: opened.isStandIn,
                    openStore: {
                        let opened = Storage.open(at: url, unlocked: true)
                        SuggestionTests.containers.append(opened.container)
                        return opened
                    }))
            model.memoryWithoutModel = true
            model.unlocked = { !locked }
            return model
        }

        func remove() { try? FileManager.default.removeItem(at: folder) }
    }

    private func add(_ id: String, _ type: String = "Running", at start: Date, to model: AppModel) {
        model.record(
            AgentAction(
                id: "add-\(id)", kind: .addWorkout, planItemId: "\(id)", before: nil,
                after: Slot(start: start, end: start.addingTimeInterval(1500), activityType: type), reason: "", createdAt: Fixture.at(8)))
        model.save()
    }

    // MARK: The words on the calendar

    /// Notes typed on a home workout's event are there after the app was closed, before and after its week is filled in
    /// again, and after "Forget everything".
    @Test func notesTypedOnAnEventSurviveAColdLaunch() async throws {
        let phone = try Phone()
        defer { phone.remove() }
        let first = try phone.open()
        var rules = UserRules()
        rules.isOn = true
        rules.save(to: phone.settings)
        first.userRules = rules
        await first.loadHomeWeek()
        let day = try #require(first.homeWeek?.days.first { $0.trains && $0.day > first.todayISO && first.homeWeekContent[$0.day] != nil }?.day)
        let start = try #require(LocalTime.wallDate(day: day, clock: "16:40", calendar: Fixture.calendar))
        add("home", "TraditionalStrengthTraining", at: start, to: first)
        await first.fillHomeWeek()
        let line = try #require(first.movementLine(day))
        #expect(phone.calendar.event(for: "home")?.notes.contains(line) == true)
        phone.calendar.retype("home", notes: "Bring water")

        let next = try phone.open()
        #expect(next.homeWeekContent.isEmpty && !next.calendarNotesKnown, "nothing is filled in at launch")
        #expect(phone.calendar.event(for: "home")?.notes == "Bring water")
        // The time still follows the plan before the words are known.
        let item = try #require(next.plan.first)
        next.move(item, to: start.addingTimeInterval(3600))
        #expect(phone.calendar.event(for: "home")?.start == start.addingTimeInterval(3600) && phone.calendar.event(for: "home")?.notes == "Bring water")
        next.move(try #require(next.plan.first), to: start)

        await next.fillHomeWeek()
        #expect(next.calendarNotesKnown && next.movementLine(day) == line)
        #expect(phone.calendar.event(for: "home")?.notes == "Bring water")

        next.forgetHistory()
        #expect(phone.calendar.event(for: "home")?.notes == "Bring water")
        #expect(phone.calendar.created.count == 1 && phone.calendar.deleted.isEmpty)
    }

    /// Notes that weren't known when the event was made are written as soon as they are, and what was last written is not
    /// taken for the plan's words while they aren't.
    @Test func wordsNotKnownYetAreNeitherWrittenNorTakenForTheLastOnes() throws {
        let slot = Slot(start: Fixture.at(17), end: Fixture.at(17, 25), activityType: "TraditionalStrengthTraining")
        func entry(_ marks: CalendarEntry.Marks) throws -> CalendarEntry {
            try #require(CalendarEntry.entries(.init(plan: [PlanItem(id: "home", slot: slot)], calendar: Fixture.calendar, marks: marks)).first)
        }
        let known = try entry(.init(notes: ["2026-11-19": "Full-body: Bridge."]))
        let unknown = try entry(.init(notesKnown: false))
        let written = WrittenEvents([known])
        #expect(CalendarChanges(desired: [unknown], existing: [(id: 1, entry: known)], written: written).isEmpty)
        #expect(WrittenEvents([unknown], after: written) == written)
        // Made while they weren't known: written as they are then, and filled in later.
        let made = CalendarChanges<Int>(desired: [unknown], existing: [], written: WrittenEvents())
        let after = WrittenEvents([unknown], after: WrittenEvents(), created: made.create)
        #expect(made.create.count == 1 && after == WrittenEvents(made.create))
        let first = try #require(made.create.first)
        #expect(CalendarChanges(desired: [known], existing: [(id: 1, entry: first)], written: after).update == [.init(event: 1, entry: known)])
    }

    // MARK: Three days later

    @Test func aMoveAndAHalfDoneWorkoutAreStillThereThreeDaysLaterAndNothingIsDoneTwice() throws {
        let phone = try Phone()
        defer { phone.remove() }
        let first = try phone.open()
        let moved = Fixture.at(18, 0, dayOffset: 4)
        add("the-run", at: Fixture.at(7, 0, dayOffset: 4), to: first)
        first.move(try #require(first.plan.first), to: moved)
        let content = WorkoutContent(sessionId: "home-2026-11-19", focus: "full", minutes: 20, items: [])
        let half = WorkoutProgress(
            day: "2026-11-19", content: content, results: [WorkoutResult(movementId: "sit_to_stand", sets: [10])], startedAt: Fixture.at(8))
        half.save(to: phone.settings)
        let actions = first.appliedActions
        let calendar = phone.calendar
        let writes = (calendar.created.count, calendar.updated.count, calendar.deleted.count)
        #expect(actions.map(\.kind) == [.addWorkout, .move] && writes == (1, 1, 0))

        phone.clock.now = Clocks.morning.addingTimeInterval(72 * 3600)
        for _ in 0..<2 {
            let next = try phone.open()
            #expect(next.todayISO == "2026-11-22" && next.appliedActions == actions)
            #expect(next.plan.map(\.slot.start) == [moved])
            #expect((calendar.created.count, calendar.updated.count, calendar.deleted.count) == writes, "the change isn't sent again")
            #expect(calendar.event(for: "the-run")?.start == moved)
            // The sets done that day are kept, are not today's, and don't count as a finished session.
            #expect(WorkoutProgress.load(from: phone.settings, day: "2026-11-19") == half)
            #expect(WorkoutProgress.load(from: phone.settings, day: next.todayISO) == nil && next.workoutLog == WorkoutLog())
        }
    }

    // MARK: Locked at launch

    @Test func whatWasChangedWhileTheStoreWasLockedIsTakenOverOnce() throws {
        let phone = try Phone()
        defer { phone.remove() }
        add("the-run", at: Fixture.at(7, 0, dayOffset: 1), to: try phone.open())

        let model = try phone.open(locked: true)
        #expect(model.store.isStandIn && model.plan.isEmpty)
        add("yoga", "Yoga", at: Fixture.at(18, 0, dayOffset: 2), to: model)
        model.move(try #require(model.plan.first), to: Fixture.at(19, 0, dayOffset: 2))
        // The saved plan has a run that day already, which the locked app couldn't show.
        add("second-run", at: Fixture.at(18, 0, dayOffset: 1), to: model)
        model.store.answer("walk|1", SuggestionAnswer(accepted: false))
        model.workoutLog.record(day: "2026-11-19", results: [WorkoutResult(movementId: "sit_to_stand", sets: [12])], pain: 1)
        model.save()

        model.unlocked = { true }
        for _ in 0..<2 { model.openWhatWasLocked() }
        for reopened in [model, try phone.open()] {
            #expect(!reopened.store.isStandIn && !reopened.store.isUnsaved)
            #expect(reopened.plan.map(\.id) == ["the-run", "yoga"])
            #expect(reopened.plan.last?.slot.start == Fixture.at(19, 0, dayOffset: 2))
            #expect(reopened.appliedActions.count == 3)
            #expect(reopened.suggestionAnswers["walk|1"] == SuggestionAnswer(accepted: false))
            #expect(reopened.workoutLog.entries.count == 1 && reopened.workoutLog.didHomeSession(on: "2026-11-19"))
        }
    }

    /// A Keychain that answers "not now" until the phone is unlocked.
    private final class LockedKeychain: Sendable {
        private let isLocked = OSAllocatedUnfairLock(initialState: true)
        func unlock() { isLocked.withLock { $0 = false } }
        func answer() -> (status: OSStatus, data: Data?) {
            isLocked.withLock { $0 } ? (errSecInteractionNotAllowed, nil) : (errSecSuccess, Data("made-up-key-a1b2".utf8))
        }
    }

    @Test func aKeyThatCannotBeReadNowIsNotTakenForNone() throws {
        var key = AIKey(account: "rig-no-key-\(UUID().uuidString)")
        key.lookUp = { _ in (errSecItemNotFound, nil) }
        #expect(key.read() == .none && key.load() == nil)
        let keychain = LockedKeychain()
        key.lookUp = { _ in keychain.answer() }
        #expect(key.read() == .unreadable && key.load() == nil)

        let phone = try Phone()
        defer { phone.remove() }
        phone.aiKey = key
        let model = try phone.open()
        #expect(!model.aiConnected)
        model.openWhatWasLocked()
        #expect(!model.aiConnected, "still locked")
        keychain.unlock()
        model.openWhatWasLocked()
        #expect(model.aiKeyTail == "…a1b2" && model.aiConnected)
    }
}
