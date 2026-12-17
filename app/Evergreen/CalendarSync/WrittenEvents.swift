import Foundation
import os

/// What the app last wrote on each event of the Evergreen calendar, by plan item: the title, the notes and the times. With
/// it a sync can tell what the plan changed from what the person changed in a calendar app: the person's words are left
/// alone, and the plan takes over the person's times. Kept on this phone, locked with it; without it the plan's words are
/// written once more, and the event's own times stand.
struct WrittenEvents: Codable, Equatable, Sendable {
    struct Span: Codable, Equatable, Sendable {
        var start: Date
        var end: Date

        /// Calendar services keep whole seconds, some whole minutes; the person moves an event by minutes.
        private static let tolerance: TimeInterval = 60

        func isSame(as other: Span) -> Bool {
            abs(start.timeIntervalSince(other.start)) < Self.tolerance && abs(end.timeIntervalSince(other.end)) < Self.tolerance
        }
    }

    struct Event: Codable, Equatable, Sendable {
        var title: String
        var notes: String
        /// Nil in a file from a build that kept only the words.
        var times: Span?
        /// The times being written, kept before the calendar is touched: a write cut short is still known as the app's own.
        var writing: Span?
    }

    static let url = URL.applicationSupportDirectory.appending(path: "written-events.json")

    private(set) var items: [String: Event] = [:]
    /// When the last of the written events ends, so one that is no longer planned is still found and removed. Files from
    /// earlier builds don't have it.
    private(set) var lastEnd: Date?
    /// The calendar the events are on. Files from earlier builds don't have it.
    var calendar: String?
    /// Since when an event that was written hasn't been found, by plan item.
    private(set) var missing: [String: Date]?

    /// EventKit cuts a reading short at four years; this many days stay under that.
    private static let longestReading = 4 * 365

    init() {}

    /// What is written once the calendar matches `entries`; items no longer planned drop off. Notes that weren't known were
    /// not written over an event that was there, so what was `last` written on it still stands; a `created` one has them as they are.
    init(_ entries: [CalendarEntry], after last: WrittenEvents = WrittenEvents(), created: [CalendarEntry] = []) {
        let new = Set(created.map { CalendarEntry.itemId($0.key) })
        items = Dictionary(
            entries.map { entry in
                let item = CalendarEntry.itemId(entry.key)
                let kept = entry.notesKnown || new.contains(item) ? nil : last.items[item]?.notes
                return (item, Event(title: entry.title, notes: kept ?? entry.notes, times: entry.span))
            }, uniquingKeysWith: { _, last in last })
        lastEnd = entries.map(\.end).max()
        calendar = last.calendar
    }

    /// What is written once `changes` are made. Where the person's change waits for the plan to take it over, or an event
    /// is missing, what was last written still stands, so it is found again if the app is closed before that.
    init(_ entries: [CalendarEntry], after last: WrittenEvents, changes: CalendarChanges<some Hashable>) {
        self.init(entries, after: last, created: changes.create)
        for edit in changes.edits { items[edit.item]?.times = last.items[edit.item]?.times }
        for (item, _) in changes.missing { items[item] = last.items[item] }
        missing = changes.missing.isEmpty ? nil : changes.missing
    }

    /// This, with the times `changes` is about to write. The person's own times aren't the app's, so they are not among them.
    func writing<EventID>(_ changes: CalendarChanges<EventID>) -> WrittenEvents {
        var next = self
        let edited = Set(changes.edits.map(\.item))
        for update in changes.update {
            let item = CalendarEntry.itemId(update.entry.key)
            if !edited.contains(item) { next.items[item]?.writing = update.entry.span }
        }
        return next
    }

    /// Whether an event's times are the ones the app wrote, or was writing when it was cut short.
    func isOwn(_ span: Span, item: String) -> Bool {
        guard let event = items[item] else { return false }
        return [event.times, event.writing].contains { $0?.isSame(as: span) == true }
    }

    /// How far a sync from `start` reads the calendar back: `days`, or to the end of the last event planned in `entries` or
    /// written before, whichever is later. An event past this isn't seen, so nothing is written there either.
    func readEnd(for entries: [CalendarEntry], from start: Date, days: Int, calendar: Calendar = .current) -> Date {
        func after(_ days: Int) -> Date { calendar.date(byAdding: .day, value: days, to: start) ?? start }
        let last = (entries.map(\.end) + [lastEnd].compactMap { $0 }).reduce(after(days), max)
        return min(last, after(Self.longestReading))
    }

    /// Everywhere a moved event is looked for: a year back, and as far ahead as one reading goes.
    static func widestReading(around start: Date, calendar: Calendar = .current) -> DateInterval {
        let from = calendar.date(byAdding: .year, value: -1, to: start) ?? start
        return DateInterval(start: from, end: calendar.date(byAdding: .day, value: longestReading, to: from) ?? start)
    }

    /// The two names a run has by its length.
    private static let runNames: Set<String> = [ActivityKind.run.displayName, ActivityKind.longRun.displayName]

    /// The plan's words as they go on `current`, the event that is there: a title or notes the plan hasn't changed since the
    /// last write stay as the event has them, and so do its notes while the plan's own aren't known. The key follows the plan.
    func words(_ entry: CalendarEntry, over current: CalendarEntry) -> CalendarEntry {
        let last = items[CalendarEntry.itemId(entry.key)]
        // A run that became a long one, or the other way round, is no reason to write over a name the person typed.
        let isOnlyLength = last.map { Self.runNames.isSuperset(of: [$0.title, entry.title]) && current.title != $0.title } ?? false
        return CalendarEntry(
            key: entry.key,
            title: entry.title == last?.title || isOnlyLength ? current.title : entry.title,
            notes: !entry.notesKnown || entry.notes == last?.notes ? current.notes : entry.notes,
            start: entry.start, end: entry.end)
    }

    /// What is in `file`; nothing when it is missing or damaged. A file locked with the phone throws: it isn't empty, and
    /// taken as empty it would cost the person's own words.
    static func load(from file: URL) throws -> WrittenEvents {
        guard KeptFile.exists(file) else { return WrittenEvents() }
        do {
            return try JSONDecoder().decode(WrittenEvents.self, from: Data(contentsOf: file))
        } catch {
            guard !KeptFile.isLocked(file) else { throw CalendarSyncError.locked }
            Logger.model.failed("What was written on the calendar couldn't be read; the plan's words are written again", error)
            return WrittenEvents()
        }
    }

    func save(to file: URL) throws { try KeptFile.write(JSONEncoder().encode(self), to: file) }

    static func remove(_ file: URL = url) {
        _ = Logger.model.attempt("What was written on the calendar couldn't be removed") { try KeptFile.remove(file) }
    }
}

extension CalendarEntry {
    var span: WrittenEvents.Span { WrittenEvents.Span(start: start, end: end) }
}
