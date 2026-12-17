import EventKit
import Foundation
import Testing

@testable import Evergreen

/// The writer against the phone's real calendar. It makes a calendar of its own, plays the person's changes on it through
/// a second event store, as the Calendar app would, and removes it at the end; the other calendars are only read, to see
/// that nothing on them changed. Skipped unless `REAL_CALENDAR=1`; the first run asks for calendar access.
struct RealCalendarTests {
    private static let prefix = "Evergreen check "
    private static let isAsked = ProcessInfo.processInfo.environment["REAL_CALENDAR"] == "1"

    @Test(.enabled(if: isAsked, "It writes on the phone's real calendar.")) func thePlanAndThePersonsChangesOnARealCalendar() async throws {
        let person = EKEventStore()
        try #require(try await person.requestFullAccessToEvents(), "Calendar access is needed")
        try Self.removeCalendars(in: person)
        let title = Self.prefix + UUID().uuidString.prefix(8)
        let file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        let others = Self.others(in: person)
        do {
            try await Self.steps(Rig(writer: EventWriter(writtenFile: file, calendarTitle: title), person: person, title: title))
        } catch {
            Issue.record("Stopped: \(error)")
        }
        person.reset()
        try Self.removeCalendars(in: person)
        try? FileManager.default.removeItem(at: file)
        #expect(!person.calendars(for: .event).contains { $0.title.hasPrefix(Self.prefix) }, "the check's calendar is removed")
        #expect(Self.others(in: person) == others, "no other calendar changed")
    }

    // MARK: The steps

    private struct Rig {
        let writer: EventWriter
        let person: EKEventStore
        let title: String
        let today = Calendar.current.startOfDay(for: Date())

        func at(_ hour: Int, day: Int) throws -> Date {
            let date = try #require(Calendar.current.date(byAdding: .day, value: day, to: today))
            return try #require(Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: date))
        }

        func entry(_ id: String, _ name: String = "Run", hour: Int, day: Int = 1, minutes: Double = 40) throws -> CalendarEntry {
            let start = try at(hour, day: day)
            return CalendarEntry(
                key: try #require(URL(string: "evergreen://plan/\(id)")), title: name, notes: "Easy.", start: start, end: start.addingTimeInterval(minutes * 60)
            )
        }

        func sync(_ entries: [CalendarEntry], after seconds: TimeInterval = 0) async -> CalendarReport {
            await writer.sync(entries, from: today, days: CalendarSync.window, now: Date().addingTimeInterval(seconds))
        }

        /// The events as another app sees them.
        func events(_ id: String? = nil) throws -> [EKEvent] {
            person.reset()
            let calendar = try #require(person.calendars(for: .event).first { $0.title == title })
            let end = try at(0, day: 90)
            return person.events(matching: person.predicateForEvents(withStart: today, end: end, calendars: [calendar]))
                .filter { id == nil || $0.url?.lastPathComponent == id }
        }

        /// The person's own change of the only event for `id`.
        func change(_ id: String, _ edit: (EKEvent) -> Void) throws {
            let event = try #require(try events(id).first)
            edit(event)
            try person.save(event, span: .thisEvent, commit: true)
        }
    }

    private static func steps(_ rig: Rig) async throws {
        // Written once, also a workout past the usual three weeks.
        var run = try rig.entry("run", hour: 7)
        let far = try rig.entry("far", hour: 8, day: 40)
        for _ in 1...3 { #expect(await rig.sync([run, far]) == CalendarReport(write: .written)) }
        #expect(try rig.events().count == 2)
        #expect(try rig.events("run").map(\.startDate) == [run.start] && rig.events("far").map(\.startDate) == [far.start])

        // Dragged and stretched to an hour by the person, with a name of their own: reported, and never written back.
        let (start, end) = (try rig.at(9, day: 2), try rig.at(10, day: 2))
        try rig.change("run") { ($0.startDate, $0.endDate, $0.title) = (start, end, "Run with Sam") }
        let moved = CalendarEdit(item: "run", change: .moved(start: start, end: end))
        for _ in 1...2 { #expect(await rig.sync([run, far]).edits == [moved]) }
        run = try rig.entry("run", "Long run", hour: 9, day: 2, minutes: 60)
        for _ in 1...2 { #expect(await rig.sync([run, far]) == CalendarReport(write: .written)) }
        var event = try #require(try rig.events("run").first)
        #expect(event.startDate == start && event.endDate == end && event.title == "Run with Sam")

        // The plan's own move still reaches the event.
        run = try rig.entry("run", "Long run", hour: 11, day: 2, minutes: 60)
        #expect(await rig.sync([run, far]).edits.isEmpty)
        event = try #require(try rig.events("run").first)
        #expect(try event.startDate == run.start && rig.events().count == 2)

        // Made an all-day event: left alone until the plan changes, then it has a time again.
        try rig.change("run") { $0.isAllDay = true }
        #expect(await rig.sync([run, far]).edits.isEmpty)
        #expect(try rig.events("run").map(\.isAllDay) == [true])
        run = try rig.entry("run", "Long run", hour: 12, day: 2, minutes: 60)
        #expect(await rig.sync([run, far]).edits.isEmpty)
        event = try #require(try rig.events("run").first)
        #expect(!event.isAllDay && event.startDate == run.start && event.endDate == run.end)

        // Deleted by the person: not made again, and reported once that is certain.
        try rig.person.remove(event, span: .thisEvent, commit: true)
        #expect(await rig.sync([run, far]) == CalendarReport(write: .written, missing: ["run"]))
        let later = await rig.sync([run, far], after: CalendarEdit.certainAfter + 1)
        #expect(later.edits == [CalendarEdit(item: "run", change: .removed)])
        #expect(try rig.events("run").isEmpty)

        // Out of the plan: its event goes too.
        #expect(await rig.sync([]).write == .written)
        #expect(try rig.events().isEmpty)
    }

    // MARK: The phone's calendars

    /// Only calendars this check made.
    private static func removeCalendars(in store: EKEventStore) throws {
        for calendar in store.calendars(for: .event) where calendar.title.hasPrefix(prefix) { try store.removeCalendar(calendar, commit: true) }
    }

    /// The other calendars' events around today, by identifier and time.
    private static func others(in store: EKEventStore) -> Set<String> {
        let calendars = store.calendars(for: .event).filter { !$0.title.hasPrefix(prefix) }
        guard !calendars.isEmpty else { return [] }
        let month: TimeInterval = 30 * 24 * 60 * 60
        let span = store.predicateForEvents(withStart: Date(timeIntervalSinceNow: -month), end: Date(timeIntervalSinceNow: 3 * month), calendars: calendars)
        return Set(
            store.events(matching: span).map { "\($0.calendarItemIdentifier) \($0.startDate.timeIntervalSince1970) \($0.endDate.timeIntervalSince1970)" })
    }
}
