import Foundation
import SwiftData
import Testing

@testable import Evergreen

/// The store on disk: opened again with everything in it, left alone while the phone is locked, and the workout log in it.
/// Each test has a folder of its own, and none touches the app's.
@MainActor
struct KeptStoreTests {
    private let thursday = "2026-11-19", friday = "2026-11-20"

    private func folder() throws -> URL {
        let folder = URL.temporaryDirectory.appending(path: "store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private func planStore(_ container: ModelContainer, day: Date = Fixture.storyDay) -> PlanStore {
        SuggestionTests.containers.append(container)
        return PlanStore(context: container.mainContext, today: day, calendarSync: RecordingCalendar())
    }

    private func run(at start: Date) -> Slot { Slot(start: start, end: start.addingTimeInterval(2400), activityType: "Running") }

    private func add(_ id: String, at start: Date, to store: PlanStore) {
        store.record(
            AgentAction(
                id: "add-\(id)", kind: .addWorkout, planItemId: PlanEntryID(id), before: nil, after: run(at: start), reason: "", createdAt: Fixture.at(8)))
    }

    /// Lets nobody read the store's file, as the system does with a locked phone.
    private func lock(_ url: URL, _ isLocked: Bool) throws {
        try FileManager.default.setAttributes([.posixPermissions: isLocked ? 0o000 : 0o644], ofItemAtPath: url.path(percentEncoded: false))
    }

    // MARK: Opening it again

    @Test func aGoodStoreOpensAgainWithItsPlanItsMoveAndItsLog() throws {
        let folder = try folder()
        let url = folder.appending(path: "Evergreen.store")
        let settings = UnitTests.freshSettings()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = planStore(Storage.open(at: url, unlocked: true).container)
        let before = Fixture.at(7, 0, dayOffset: 1)
        let after = Fixture.at(18, 0, dayOffset: 1)
        add("the-run", at: before, to: first)
        first.record(
            AgentAction(id: "move-1", kind: .move, planItemId: "the-run", before: run(at: before), after: run(at: after), reason: "", createdAt: Fixture.at(9)))
        var log = WorkoutLog()
        log.record(day: thursday, results: [WorkoutResult(movementId: "sit_to_stand", sets: [12, 11])], pain: 1)
        first.keep(log)
        #expect(first.save() && !first.saveFailed)

        for offset in [0, 1] {
            let opened = Storage.open(at: url, unlocked: true)
            #expect(!opened.isStandIn)
            let again = planStore(opened.container, day: Fixture.at(0, 0, dayOffset: offset))
            again.startDay(Fixture.at(0, 0, dayOffset: offset))
            #expect(again.save() && !again.isStandIn)
            #expect(again.plan(on: [], calendar: Fixture.calendar).map(\.slot.start) == [after])
            #expect(again.workoutLog(importing: settings) == log)
            #expect(try opened.container.mainContext.fetchCount(FetchDescriptor<Run>()) == 1, "never a second run beside the first")
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).allSatisfy { !$0.contains("unreadable") })
    }

    /// Closed in the middle of a workout, with a move made: both are there when the app opens on the same store.
    @Test func aHalfDoneWorkoutAndAMoveAreThereWhenTheAppOpensAgain() throws {
        let folder = try folder()
        let url = folder.appending(path: "Evergreen.store")
        let settings = UnitTests.freshSettings()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try app(at: url, settings: settings)
        let start = Fixture.at(17, 0)
        first.record(
            AgentAction(
                id: "add-home", kind: .addWorkout, planItemId: "home", before: nil,
                after: Slot(start: start, end: start.addingTimeInterval(1500), activityType: "TraditionalStrengthTraining"), reason: "",
                createdAt: Fixture.at(8)))
        first.save()
        let item = try #require(first.plan.first)
        first.move(item, to: Fixture.at(18, 0))
        let content = WorkoutContent(sessionId: "home-\(thursday)", focus: "full", minutes: 20, items: [])
        WorkoutProgress(day: thursday, content: content, results: [WorkoutResult(movementId: "sit_to_stand", sets: [10])], startedAt: Fixture.at(8)).save(
            to: settings)

        let next = try app(at: url, settings: settings)
        #expect(next.plan.map(\.slot.start) == [Fixture.at(18, 0)])
        #expect(WorkoutProgress.load(from: settings, day: thursday)?.results.first?.sets == [10])
        #expect(!next.workoutLog.didHomeSession(on: thursday), "half done isn't done")
    }

    private func app(at url: URL, settings: UserDefaults, isStandIn: Bool = false) throws -> AppModel {
        let opened = Storage.open(at: url, unlocked: !isStandIn)
        SuggestionTests.containers.append(opened.container)
        let model = AppModel(
            context: opened.container.mainContext,
            setup: AppModel.Setup(
                memory: nil, aiKey: AIKey(account: "rig-no-key-\(UUID().uuidString)"), settings: settings, health: HealthHistory(),
                calendar: Fixture.calendar, clock: { Clocks.morning }, calendarSync: RecordingCalendar(), healthReader: ScriptedHealth(),
                isStandIn: opened.isStandIn, openStore: { Storage.open(at: url, unlocked: true) }))
        model.unlocked = { !isStandIn }
        return model
    }

    // MARK: Locked with the phone

    @Test func aStoreThatIsLockedIsLeftAloneAndOpenedLater() throws {
        let folder = try folder()
        let url = folder.appending(path: "Evergreen.store")
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = planStore(Storage.open(at: url, unlocked: true).container)
        add("the-run", at: Fixture.at(7, 0, dayOffset: 1), to: first)
        #expect(first.save())

        try lock(url, true)
        #expect(Storage.isLocked(url))
        // Said to be unlocked, but the file says otherwise: the file is believed.
        let opened = Storage.open(at: url, unlocked: true)
        #expect(opened.isStandIn)
        let standIn = PlanStore(context: opened.container.mainContext, today: Fixture.storyDay, calendarSync: RecordingCalendar(), isStandIn: true)
        #expect(standIn.plan(on: [], calendar: Fixture.calendar).isEmpty)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).allSatisfy { !$0.contains("unreadable") })

        try lock(url, false)
        let unlocked = Storage.open(at: url, unlocked: true)
        SuggestionTests.containers.append(unlocked.container)
        #expect(!unlocked.isStandIn && standIn.open(unlocked.container, today: Fixture.storyDay) && !standIn.isStandIn)
        standIn.save()
        #expect(standIn.appliedActions.map(\.planItemId) == ["the-run"])
    }

    @Test func anAnswerOnTheLockScreenIsKeptWhenTheAppStartedLocked() async throws {
        let folder = try folder()
        let url = folder.appending(path: "Evergreen.store")
        let settings = UnitTests.freshSettings()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = planStore(Storage.open(at: url, unlocked: true).container)
        add("the-run", at: Fixture.at(7, 0, dayOffset: 1), to: first)
        #expect(first.save())

        let model = try app(at: url, settings: settings, isStandIn: true)
        #expect(model.store.isStandIn && model.plan.isEmpty)
        await model.handleWorkoutAction(.alreadyDone, day: thursday)
        #expect(WorkoutAnswer.waiting(in: settings) == [.doneAnotherWay(day: thursday)])
        #expect(model.store.isStandIn && model.workoutLog.didHomeSession(on: thursday))

        model.unlocked = { true }
        model.openWhatWasLocked()
        #expect(!model.store.isStandIn && model.plan.map(\.id) == ["the-run"])
        #expect(model.workoutLog.didOtherWay(thursday) && WorkoutAnswer.waiting(in: settings).isEmpty)
        #expect(model.store.workoutLog(importing: settings).didOtherWay(thursday), "and the store has it")
    }

    /// No store on disk can be opened: the app runs on a stand-in that takes nothing over.
    @Test func whenNoStoreOpensNothingIsMovedIntoTheOneInMemory() throws {
        let folder = try folder()
        let settings = UnitTests.freshSettings()
        defer { try? FileManager.default.removeItem(at: folder) }
        // A file where the store's folder should be: nothing can be opened or made there.
        let blocked = folder.appending(path: "blocked")
        try Data("x".utf8).write(to: blocked)
        let opened = Storage.open(at: blocked.appending(path: "Evergreen.store"), unlocked: true)
        #expect(opened.isStandIn)

        var log = WorkoutLog()
        log.record(day: thursday, results: [WorkoutResult(movementId: "sit_to_stand", sets: [12])], pain: nil)
        settings.set(try JSONEncoder().encode(log), forKey: WorkoutLog.oldKey)
        SuggestionTests.containers.append(opened.container)
        let store = PlanStore(context: opened.container.mainContext, today: Fixture.storyDay, calendarSync: RecordingCalendar(), isStandIn: opened.isStandIn)
        #expect(store.workoutLog(importing: settings) == WorkoutLog() && settings.object(forKey: WorkoutLog.oldKey) != nil)
    }

    @Test func aStoreSetAsideCanBePutBack() throws {
        let folder = try folder()
        let url = folder.appending(path: "Evergreen.store")
        defer { try? FileManager.default.removeItem(at: folder) }
        for file in Storage.files(of: url).prefix(2) { try Data("old".utf8).write(to: file) }
        let aside = Storage.setAside(url)
        #expect(!KeptFile.exists(url) && KeptFile.exists(aside))
        // What a fresh store that didn't open left behind makes way.
        for file in Storage.files(of: url) { try Data("new".utf8).write(to: file) }
        Storage.putBack(aside, to: url)
        #expect(try Storage.files(of: url).map { KeptFile.exists($0) ? try String(contentsOf: $0, encoding: .utf8) : "" } == ["old", "old", ""])
        #expect(!KeptFile.exists(aside))
    }

    @Test func aStoreSetAsideGoesAfterAMonth() throws {
        let folder = try folder()
        let url = folder.appending(path: "Evergreen.store")
        let now = Date()
        defer { try? FileManager.default.removeItem(at: folder) }
        func aside(_ age: TimeInterval) -> String { "Evergreen.store.unreadable-\(Int(now.addingTimeInterval(-age).timeIntervalSince1970))" }
        let old = aside(Storage.unreadableKept + 60)
        let new = aside(60)
        for name in [old, old + "-wal", new, "other.txt"] { try Data("x".utf8).write(to: folder.appending(path: name)) }
        func names() throws -> Set<String> { Set(try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) }
        Storage.removeUnreadable(beside: url, olderThan: Storage.unreadableKept, now: now)
        #expect(try names() == [new, "other.txt"])
        Storage.removeUnreadable(beside: url, olderThan: 0, now: now)
        #expect(try names() == ["other.txt"])
    }

    // MARK: Writing that fails

    @Test func aChangeThatCannotBeWrittenIsSaidKeptAndWrittenLater() throws {
        struct Full: Error {}
        let rig = try AppRig()
        let store = rig.model.store
        let write = store.write
        store.write = { _ in throw Full() }
        try rig.plan(.run, id: "the-run", day: 1, hour: 7)
        #expect(rig.model.plan.map(\.id) == ["the-run"] && store.isUnsaved)
        #expect(rig.model.storeProblem != nil && rig.model.lastWrite == .partlyWritten)
        store.write = write
        rig.model.save()
        #expect(rig.model.storeProblem == nil && !store.isUnsaved && rig.model.plan.map(\.id) == ["the-run"])
    }

    // MARK: The workout log

    @Test func theLogInTheSettingsMovesToTheStoreOnce() throws {
        let rig = try AppRig()
        let store = rig.model.store
        var log = WorkoutLog()
        log.record(day: thursday, results: [WorkoutResult(movementId: "sit_to_stand", sets: [12])], pain: nil)
        rig.settings.set(try JSONEncoder().encode(log), forKey: WorkoutLog.oldKey)
        // Not while it can't be written to the store.
        struct Full: Error {}
        let write = store.write
        store.write = { _ in throw Full() }
        #expect(store.workoutLog(importing: rig.settings) == log && rig.settings.object(forKey: WorkoutLog.oldKey) != nil)
        store.write = write
        #expect(store.workoutLog(importing: rig.settings) == log && rig.settings.object(forKey: WorkoutLog.oldKey) == nil)
        #expect(store.workoutLog(importing: rig.settings) == log)
    }

    @Test func aLogThatCannotBeReadIsKeptBesideTheNewOne() throws {
        let rig = try AppRig()
        let store = rig.model.store
        let broken = Data("not a log".utf8)
        rig.settings.set(broken, forKey: WorkoutLog.oldKey)
        #expect(store.workoutLog(importing: rig.settings) == WorkoutLog())
        var log = WorkoutLog()
        log.markDoneAnotherWay(friday)
        store.keep(log)
        #expect(store.run.keptWorkoutLog.unreadable == [broken] && store.run.keptWorkoutLog.log == log)
        #expect(rig.settings.object(forKey: WorkoutLog.oldKey) == nil)
    }

    @Test func oneUnreadableRowLosesOnlyItself() throws {
        var log = WorkoutLog()
        log.record(day: thursday, results: [WorkoutResult(movementId: "sit_to_stand", sets: [12])], pain: nil)
        var json = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(log)) as? [String: Any])
        json["entries"] = [["movementId": 7]] + (try #require(json["entries"] as? [Any]))
        json["doneDays"] = [thursday, 5, friday]
        let read = KeptWorkoutLog(old: try JSONSerialization.data(withJSONObject: json))
        #expect(read.unreadable.isEmpty && read.log.entries == log.entries && read.log.doneDays == [thursday, friday])
    }

    // MARK: Old history

    @Test func whatIsLongOverGoesAndWhatIsAheadStays() throws {
        let store = try AppRig().model.store
        add("old", at: Fixture.at(7, 0, dayOffset: -120), to: store)
        add("ahead", at: Fixture.at(7, 0, dayOffset: 1), to: store)
        store.dropOldHistory(before: Fixture.at(0, 0, dayOffset: -90))
        store.save()
        // The old one was recorded today, so it is still inside the time kept; judged from tomorrow on it is over.
        #expect(Set(store.appliedActions.compactMap(\.planItemId)) == ["old", "ahead"])
        store.dropOldHistory(before: Fixture.at(8, 30))
        store.save()
        #expect(store.appliedActions.map(\.planItemId) == ["ahead"])
    }
}
