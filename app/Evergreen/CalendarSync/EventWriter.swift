import EventKit
import os

/// Writes the Evergreen calendar. EventKit's reads and saves are synchronous and slow on a full calendar, so they run on
/// this actor, off the main thread, with an event store of its own (as `EventReader` does). It is only asked once
/// calendar access is on (`CalendarSync`), so its store always sees the calendars.
actor EventWriter {
    private var kept: EKEventStore?
    /// Where what was last written on each event is kept.
    private let writtenFile: URL
    /// The app's own calendar; the check on a real calendar (`RealCalendarTests`) writes one of its own.
    private let calendarTitle: String
    private let log = Logger(subsystem: "com.evergreentraining.app", category: "calendar")

    /// How far around the story day a fresh start clears the calendar: from this many days back, for this many days.
    private static let clearedBack = 30
    private static let clearedDays = 60

    init(writtenFile: URL = WrittenEvents.url, calendarTitle: String = CalendarSync.calendarTitle) {
        self.writtenFile = writtenFile
        self.calendarTitle = calendarTitle
    }

    private var store: EKEventStore {
        if let kept { return kept }
        let store = EKEventStore()
        kept = store
        return store
    }

    /// Makes the calendar match `entries` from `storyDay` on: creates, changes in place and
    /// removes the app's events. Earlier days stay as history. A title or notes the person changed in a calendar app stay
    /// until the plan's own change (`WrittenEvents`), and alerts are never touched. Times the person changed there, and
    /// events they deleted, are left as they are and reported, for the plan to take over (`CalendarChanges`).
    func sync(_ entries: [CalendarEntry], from storyDay: Date, days: Int, now: Date = Date()) -> CalendarReport {
        do {
            var written = try WrittenEvents.load(from: writtenFile)
            let found = existingCalendar()
            let calendar = try found ?? newCalendar()
            // An earlier build kept no calendar beside the words: its events are on the one that is there.
            let isSame = found != nil && (written.calendar ?? calendar.calendarIdentifier) == calendar.calendarIdentifier
            let end = written.readEnd(for: entries, from: storyDay, days: days)
            let entries = entries.filter { $0.start < end }
            let events = planEvents(entries, in: calendar, span: DateInterval(start: storyDay, end: end), written: written)
            let changes = CalendarChanges(
                desired: entries,
                existing: events.indices.map { (id: $0, entry: CalendarEntry(events[$0])) },
                written: written, reading: CalendarReading(now: now, isSameCalendar: isSame)
            )
            if !changes.isEmpty {
                // Kept first: a write cut short halfway is known as the app's own, not taken for the person's change.
                try written.writing(changes).save(to: writtenFile)
                try write(changes, over: events, in: calendar)
                log.info("Synced: \(changes.create.count) created, \(changes.update.count) changed, \(changes.delete.count) removed")
            }
            let before = written
            written = WrittenEvents(entries, after: written, changes: changes)
            written.calendar = calendar.calendarIdentifier
            if written != before || !changes.isEmpty { try written.save(to: writtenFile) }
            return CalendarReport(write: .written, edits: changes.edits, missing: Set(changes.missing.keys))
        } catch {
            // The plan stays in the app either way; the next sync tries again. Nothing half read is taken for a change.
            kept?.reset()
            log.failed("The Evergreen calendar couldn't be written", error)
            return CalendarReport(write: .failed)
        }
    }

    /// The app's events in the synced time, and those the person moved out of it: a workout whose event was written but
    /// isn't there is looked for a year back and as far ahead as the calendar can be read.
    private func planEvents(_ entries: [CalendarEntry], in calendar: EKCalendar, span: DateInterval, written: WrittenEvents) -> [EKEvent] {
        let events = appEvents(in: calendar, from: span.start, to: span.end)
        let found = Set(events.compactMap(\.url).map(CalendarEntry.itemId))
        let lost = Set(entries.map { CalendarEntry.itemId($0.key) }).subtracting(found).intersection(written.items.keys)
        guard !lost.isEmpty else { return events }
        // The phone may be behind the account: it is asked to catch up before the next look.
        store.refreshSourcesIfNecessary()
        let widest = WrittenEvents.widestReading(around: span.start)
        return events + appEvents(in: calendar, from: widest.start, to: widest.end).filter { $0.url.map { lost.contains(CalendarEntry.itemId($0)) } ?? false }
    }

    /// Creates, changes and removes the app's events as `changes` says, `events` being the ones read back, and commits them
    /// together: all of them or none.
    private func write(_ changes: CalendarChanges<Int>, over events: [EKEvent], in calendar: EKCalendar) throws {
        for entry in changes.create {
            let event = EKEvent(eventStore: store)
            event.calendar = calendar
            event.apply(entry)
            try store.save(event, span: .thisEvent, commit: false)
        }
        for update in changes.update {
            events[update.event].apply(update.entry)
            try store.save(events[update.event], span: .thisEvent, commit: false)
        }
        for index in changes.delete {
            try store.remove(events[index], span: .thisEvent, commit: false)
        }
        try store.commit()
    }

    /// Removes every event the app made in the month around the story day and after it as far as it wrote, and
    /// any test meeting an older build left, so a fresh start has a clean calendar.
    func removeAllEvents(around storyDay: Date) {
        let start = Calendar.current.date(byAdding: .day, value: -Self.clearedBack, to: storyDay) ?? storyDay
        let end = Calendar.current.date(byAdding: .day, value: Self.clearedDays, to: start) ?? start
        let testMeetings = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .filter { $0.url?.scheme == CalendarSync.testMeetingScheme || $0.url?.scheme == CalendarSync.legacyTestMeetingScheme }
        do {
            let planEnd = try WrittenEvents.load(from: writtenFile).readEnd(for: [], from: start, days: Self.clearedDays)
            let planEvents = existingCalendar().map { appEvents(in: $0, from: start, to: planEnd) } ?? []
            for event in planEvents + testMeetings {
                try store.remove(event, span: .thisEvent, commit: false)
            }
            try store.commit()
            WrittenEvents.remove(writtenFile)
        } catch {
            store.reset()
            log.failed("The calendar couldn't be cleared", error)
        }
    }

    // MARK: The calendar

    private func existingCalendar() -> EKCalendar? {
        store.calendars(for: .event).first { $0.title == calendarTitle && $0.allowsContentModifications }
    }

    private func newCalendar() throws -> EKCalendar {
        guard let source = preferredSource() else { throw CalendarSyncError.noSource }
        let calendar = EKCalendar(for: .event, eventStore: store)
        calendar.title = calendarTitle
        calendar.source = source
        // The colour of a planned workout (docs/design/DESIGN.md), light mode.
        calendar.cgColor = CGColor(srgbRed: 0xA8 / 255, green: 0x44 / 255, blue: 0x6F / 255, alpha: 1)
        try store.saveCalendar(calendar, commit: true)
        log.info("Created the Evergreen calendar")
        return calendar
    }

    /// iCloud first, so the calendar shows on the person's other devices, then
    /// on the phone itself.
    private func preferredSource() -> EKSource? {
        store.sources.first { $0.sourceType == .calDAV && $0.title == "iCloud" }
            ?? store.sources.first { $0.sourceType == .local }
            ?? store.defaultCalendarForNewEvents?.source
    }

    private func appEvents(in calendar: EKCalendar, from start: Date, to end: Date) -> [EKEvent] {
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: [calendar])
        return store.events(matching: predicate).filter { CalendarEntry.isAppKey($0.url) }
    }
}

extension CalendarEntry {
    /// The entry an existing app event currently matches.
    fileprivate init(_ event: EKEvent) {
        self.init(
            key: event.url ?? URL(filePath: "/"),
            title: event.title ?? "",
            notes: event.notes ?? "",
            start: event.startDate,
            end: event.endDate,
            isAllDay: event.isAllDay
        )
    }
}

extension EKEvent {
    /// The entry's own fields; alerts and anything else the person set on the event stay. Only what differs is set, so a
    /// save for a new title or note carries no time.
    fileprivate func apply(_ entry: CalendarEntry) {
        if url != entry.key { url = entry.key }
        if title != entry.title { title = entry.title }
        if (notes ?? "") != entry.notes { notes = entry.notes }
        if isAllDay != entry.isAllDay { isAllDay = entry.isAllDay }
        if startDate != entry.start { startDate = entry.start }
        if endDate != entry.end { endDate = entry.end }
    }
}
