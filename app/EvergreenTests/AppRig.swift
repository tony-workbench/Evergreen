import Foundation
import SwiftData

@testable import Evergreen

/// A clock a test sets and moves; the app model reads it instead of the device's.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(_ now: Date) { value = now }

    var now: Date {
        get { lock.withLock { value } }
        set { lock.withLock { value = newValue } }
    }
}

/// The Evergreen calendar as a list of events, kept in line with the plan by
/// the same comparison the device's calendar uses, and counting what each
/// sync created, changed and removed. Also the meetings on the person's other calendars.
@MainActor
final class RecordingCalendar: PlanCalendar {
    var access: CalendarAccess
    var onChange: (@MainActor () -> Void)?
    /// Meetings on the person's other calendars.
    var meetings: [Busy] = []
    /// Every write fails, and changes nothing.
    var failsToWrite = false
    /// Events that are there but that a reading doesn't give, as when the calendar is still loading.
    var unread: Set<String> = []
    /// The next sync finds no Evergreen calendar and makes a new one: another account, or the calendar was deleted.
    var isReplaced = false
    /// The time a sync takes it to be.
    var now: () -> Date = { Clocks.morning }
    /// Called when the busy times are read, before they are given: a test can hold a reading, or change something meanwhile.
    var whileReading: (@MainActor () async -> Void)?

    /// What is on the Evergreen calendar now.
    private(set) var events: [CalendarEntry] = []
    private(set) var created: [CalendarEntry] = []
    private(set) var updated: [CalendarEntry] = []
    private(set) var deleted: [CalendarEntry] = []
    private(set) var cleared = 0
    /// What was last written on each event, as the device's calendar keeps it.
    private var written = WrittenEvents()

    init(access: CalendarAccess = .on) { self.access = access }

    func requestAccess() async -> Bool {
        access = .on
        return true
    }

    func sync(_ entries: [CalendarEntry], from storyDay: Date, done: @escaping @MainActor (CalendarReport) -> Void) {
        guard access == .on else { return done(CalendarReport(write: .none)) }
        guard !failsToWrite else { return done(CalendarReport(write: .failed)) }
        if isReplaced { events = [] }
        // As the device's calendar: only events from the story day to the end of the reading are read back; earlier ones stay as history.
        let end = written.readEnd(for: entries, from: storyDay, days: CalendarSync.window, calendar: Fixture.calendar)
        let entries = entries.filter { $0.start < end }
        let readable = events.indices.filter { !unread.contains(CalendarEntry.itemId(events[$0].key)) }
        let inside = readable.filter { events[$0].end > storyDay && events[$0].start < end }
        // An event of a planned workout that isn't there is looked for everywhere.
        let lost = Set(entries.map { CalendarEntry.itemId($0.key) }).subtracting(inside.map { CalendarEntry.itemId(events[$0].key) })
            .intersection(written.items.keys)
        let outside = readable.filter { !inside.contains($0) && lost.contains(CalendarEntry.itemId(events[$0].key)) }
        let changes = CalendarChanges(
            desired: entries, existing: (inside + outside).map { (id: $0, entry: events[$0]) },
            written: written, reading: CalendarReading(now: now(), isSameCalendar: !isReplaced))
        isReplaced = false
        written = WrittenEvents(entries, after: written, changes: changes)
        var next = events
        for update in changes.update { next[update.event] = update.entry }
        updated += changes.update.map(\.entry)
        deleted += changes.delete.map { events[$0] }
        next = next.enumerated().filter { !changes.delete.contains($0.offset) }.map(\.element)
        next += changes.create
        created += changes.create
        events = next
        done(CalendarReport(write: .written, edits: changes.edits, missing: Set(changes.missing.keys)))
    }

    func removeAllEvents(around storyDay: Date) {
        cleared += 1
        events = []
        written = WrittenEvents()
    }

    /// The person types other notes on an event in the Calendar app.
    func retype(_ planItemId: String, notes: String) {
        events = events.map { event in
            guard event.key.lastPathComponent == planItemId else { return event }
            return CalendarEntry(key: event.key, title: event.title, notes: notes, start: event.start, end: event.end)
        }
    }

    /// The person gives an event another name there.
    func rename(_ planItemId: String, title: String) {
        events = events.map { event in
            guard event.key.lastPathComponent == planItemId else { return event }
            return CalendarEntry(key: event.key, title: title, notes: event.notes, start: event.start, end: event.end)
        }
    }

    /// The person gives an event other times in the Calendar app, or one that syncs with it.
    func drag(_ planItemId: String, to start: Date, minutes: Double? = nil, allDay: Bool = false) {
        events = events.map { event in
            guard event.key.lastPathComponent == planItemId else { return event }
            var event = event
            let length = minutes.map { $0 * 60 } ?? event.end.timeIntervalSince(event.start)
            (event.start, event.end, event.isAllDay) = (start, start.addingTimeInterval(length), allDay)
            return event
        }
    }

    /// The person deletes an event there.
    func delete(_ planItemId: String) {
        events.removeAll { $0.key.lastPathComponent == planItemId }
    }

    /// A second event for a plan item, as an earlier build left them.
    func duplicate(_ planItemId: String) {
        events += events.filter { $0.key.lastPathComponent == planItemId }.prefix(1)
    }

    func busyTimes(from storyDay: Date) async -> [Busy] {
        let read = access == .on ? meetings.sorted { $0.start < $1.start } : []
        await whileReading?()
        return read
    }

    /// All-day or free events with a place, as the calendar would give them.
    var placed: [Busy] = []
    func placedEvents(from storyDay: Date) async -> [Busy] {
        access == .on ? placed : []
    }

    func hasEvents(from storyDay: Date) async -> Bool {
        access == .on && !(meetings + placed).isEmpty
    }

    /// The event for a plan item, by the item's id at the end of its key.
    func event(for planItemId: String) -> CalendarEntry? {
        events.first { $0.key.lastPathComponent == planItemId }
    }
}

/// Apple Health as a script: what the next read returns, and how often it was read.
final class ScriptedHealth: HealthReading, @unchecked Sendable {
    private let lock = NSLock()
    private var answer: HealthHistory?
    private var count = 0

    /// Nil is a read that failed.
    init(_ answer: HealthHistory? = nil) { self.answer = answer }

    var isAvailable: Bool { true }
    var reads: Int { lock.withLock { count } }
    func willReturn(_ history: HealthHistory?) { lock.withLock { answer = history } }

    func read(now: Date, calendar: Calendar) async -> HealthHistory? {
        lock.withLock {
            count += 1
            return answer
        }
    }
}

/// A forecast that counts how often it is asked: dry, except 6 AM to noon on one day.
final class CountingForecast: ForecastProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    let wetDay: Date?
    let calendar: Calendar

    init(wetDay: Date?, calendar: Calendar) {
        self.wetDay = wetDay
        self.calendar = calendar
    }

    var requests: Int { lock.withLock { count } }

    func forecast(at place: Coordinate, now: Date) async throws -> Forecast {
        lock.withLock { count += 1 }
        let from = calendar.startOfDay(for: now)
        let hours = (0..<72).map { index -> Forecast.Hour in
            let start = from.addingTimeInterval(Double(index) * 3600)
            let hour = calendar.component(.hour, from: start)
            let wet = wetDay.map { calendar.isDate(start, inSameDayAs: $0) && (6..<12).contains(hour) } ?? false
            return Forecast.Hour(start: start, probability: wet ? 85 : 5, millimeters: wet ? 2.4 : 0)
        }
        return Forecast(hours: hours, fetchedAt: now, place: place.rounded)
    }
}

/// The times of day the clock-dependent tests run at, on Thursday 19 November 2026
/// in Los Angeles: mid-morning, late evening, and just after midnight.
enum Clocks {
    static let morning = Fixture.at(9)
    static let lateEvening = Fixture.at(23, 30)
    static let justAfterMidnight = Fixture.at(0, 5)
    static let all = [morning, lateEvening, justAfterMidnight]
}

/// The app model as the app makes it for the device, with everything outside
/// it replaced: a clock the test sets, a fixed time zone, a recording
/// calendar, scripted Apple Health, its own memory folder and settings, and
/// (when asked) trigger parts that count what they were asked for.
/// Nothing reaches the device's calendar, Health, Keychain or the network.
@MainActor
struct AppRig {
    let container: ModelContainer
    let model: AppModel
    let clock: TestClock
    let calendar: RecordingCalendar
    let health: ScriptedHealth
    let settings: UserDefaults
    let notices = Notices()

    /// A month of made-up history (the `jordan` fixture) ending the day before `now`.
    static func month(endingBefore now: Date) -> HealthHistory {
        PersonaFixture.load("jordan", storyDay: Fixture.calendar.startOfDay(for: now), calendar: Fixture.calendar).health
    }

    /// A 40-minute run at 7:00 on each of the `days` mornings before `now`.
    static func runs(days: Int, before now: Date) -> HealthHistory {
        let today = Fixture.calendar.startOfDay(for: now)
        let workouts =
            days == 0
            ? []
            : (1...days).map { back -> Workout in
                let start = Fixture.calendar.date(bySettingHour: 7, minute: 0, second: 0, of: Fixture.calendar.date(byAdding: .day, value: -back, to: today)!)!
                return Workout(
                    id: "rig-run-\(back)", activityType: "Running", start: start, end: start.addingTimeInterval(40 * 60),
                    effort: nil, avgHeartRate: 148, source: .health, distanceKm: 7, indoor: false)
            }
        return HealthHistory(workouts: workouts, days: [], readAt: now)
    }

    /// What a test asks of the rig; every answer has the usual default, so a test names only what it changes.
    struct Setup {
        var now: Date = Clocks.morning
        /// Apple Health's history; a month of the `jordan` fixture ending the day before `now` when nil.
        var history: HealthHistory? = nil
        /// `.me` is the person's own (empty) plan; `.tour` starts from the fixed three-workout week.
        var persona: PersonaKey = .me
        /// Whether an AI key is connected. When it is, the model is a script that can't be reached,
        /// so memory and the week come from the engines' own rules unless the test gives another script.
        var connected = true
        var calendarAccess: CalendarAccess = .on
        var healthRead: HealthHistory? = nil
        /// Google Calendar; never signed in when nil.
        var google: GoogleCalendar? = nil
    }

    /// The usual rig at another time of day.
    init(now: Date) throws {
        try self.init(Setup(now: now))
    }

    init(_ setup: Setup = Setup()) throws {
        container = try Self.container(setup)
        let clock = TestClock(setup.now)
        self.clock = clock
        calendar = RecordingCalendar(access: setup.calendarAccess)
        calendar.now = { clock.now }
        health = ScriptedHealth(setup.healthRead)
        settings = UnitTests.freshSettings()
        model = AppModel(
            context: container.mainContext,
            setup: AppModel.Setup(
                memory: try MemoryEngineTests.engine(),
                // An account nothing was ever saved under: no key is found on this machine.
                aiKey: AIKey(account: "rig-no-key-\(UUID().uuidString)"), settings: settings,
                health: setup.history ?? AppRig.month(endingBefore: setup.now),
                calendar: Fixture.calendar, clock: { clock.now }, calendarSync: calendar, healthReader: health, google: setup.google))
        Self.prepare(model, connected: setup.connected)
    }

    /// An in-memory store holding the run the model starts from.
    private static func container(_ setup: Setup) throws -> ModelContainer {
        let schema = Schema([Run.self, ActionRecord.self, LoggedWorkout.self])
        let container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        // Kept for the whole run: a model's ticks go on after its test ends.
        SuggestionTests.containers.append(container)
        let run = Run(persona: setup.persona, storyDay: Fixture.calendar.startOfDay(for: setup.now))
        run.onboarded = true
        container.mainContext.insert(run)
        return container
    }

    /// The model unlocked, with memory worked out without a model and the AI key as asked.
    private static func prepare(_ model: AppModel, connected: Bool) {
        model.aiConnection = .standard
        model.unlocked = { true }
        model.sessionKey = nil
        model.memoryWithoutModel = true
        if connected { model.scriptedModel = ScriptedModel([]) }
        model.aiKeyTail = connected ? "test" : nil
    }

    /// Connects a key that is only ever sent to a scripted network: the model is the app's own client, answered from `answers` in order.
    /// When they run out the network can't be reached.
    @discardableResult
    func connect(key: String, answers: [ScriptedNetwork.Answer]) -> ScriptedNetwork.Script {
        let network = ScriptedNetwork.session(answers)
        model.scriptedModel = nil
        model.sessionKey = key
        model.aiKeyTail = AIKey.lastFour(key)
        model.aiSession = network.session
        model.asking.aiClock = TestBudget().clock
        return network.script
    }

    /// Wires the rain and shoe checks to parts that count their calls. Rain is due 6 AM to noon on `wetDay`.
    @discardableResult
    func wireTriggers(wetDay: Date? = nil) -> (forecast: CountingForecast, places: FakePlaces, location: FakeLocation) {
        let forecast = CountingForecast(wetDay: wetDay, calendar: Fixture.calendar)
        let places = FakePlaces()
        let location = FakeLocation(.allowed)
        let notices = notices
        let calendar = calendar
        model.triggers.setUp(
            TriggerCenter.Parts(
                store: MemoryTriggerStore(), forecast: forecast, location: location, places: places,
                distance: WorkoutsRunningDistance(workouts: []),
                notify: { copy, id in
                    notices.add(copy, id)
                    return true
                }, busy: { calendar.meetings },
                plan: { [weak model] in model?.plan ?? [] }, calendar: Fixture.calendar
            ))
        return (forecast, places, location)
    }

    /// Puts a workout on the plan as if the person had added it: `day` days from today at `hour`.
    @discardableResult
    func plan(_ activity: ActivityKind, id: String, day: Int, hour: Int, minute: Int = 0, minutes: Int = 40) throws -> PlanItem {
        let cal = Fixture.calendar
        let start = cal.date(bySettingHour: hour, minute: minute, second: 0, of: cal.date(byAdding: .day, value: day, to: cal.startOfDay(for: clock.now))!)!
        let zone = cal.timeZone
        _ = model.write([
            PreviewBlock(
                id: PlanEntryID(id), sessionId: SessionID(id), activity: activity, title: activity.displayName, start: LocalTime(start, in: zone),
                end: LocalTime(start.addingTimeInterval(Double(minutes) * 60), in: zone), minutes: minutes, status: "new", reason: "You added this.")
        ])
        guard let item = model.plan.first(where: { $0.id == id }) else { throw RigError.notPlanned(id) }
        return item
    }

    /// Waits for work the model started on its own (a tick after an answer, an announcement) until `done` holds.
    func wait(_ what: String = "", until done: @MainActor () -> Bool) async throws {
        for _ in 0..<400 {
            if done() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw RigError.timedOut(what)
    }

    enum RigError: Error {
        case notPlanned(String)
        case timedOut(String)
    }
}
