import Foundation

/// What it takes to make the calendar match the plan, and what the person changed there that the plan has to take over
/// first. `EventID` points at an event loaded for this one sync; it's never stored.
///
/// Three things are compared for each workout: the plan's times, the times the app last wrote (`WrittenEvents`) and the
/// event's own. Where the event has other times than the app wrote, the person changed it, and that stands: the times are
/// not written over, also when the plan changed meanwhile, and they are reported as an edit until the plan has them.
struct CalendarChanges<EventID: Hashable>: Equatable {
    struct Update: Equatable {
        let event: EventID
        let entry: CalendarEntry
    }

    private(set) var create: [CalendarEntry] = []
    private(set) var update: [Update] = []
    private(set) var delete: [EventID] = []
    private(set) var edits: [CalendarEdit] = []
    /// Written events that aren't there, and since when. They aren't made again while it isn't certain why.
    private(set) var missing: [String: Date] = [:]

    /// Nothing to write.
    var isEmpty: Bool { create.isEmpty && update.isEmpty && delete.isEmpty }

    /// `existing` is the app's own events (the ones with its URL scheme) in the
    /// synced window. An event whose item the plan no longer has is deleted, and
    /// so is any second event for the same item. Any other is changed in place, one with an older key too.
    init(
        desired: [CalendarEntry], existing: [(id: EventID, entry: CalendarEntry)], written: WrittenEvents = WrittenEvents(),
        reading: CalendarReading = CalendarReading()
    ) {
        let wanted = Set(desired.map { CalendarEntry.itemId($0.key) })
        var kept: [String: (id: EventID, entry: CalendarEntry)] = [:]
        // Of two events for one item the one the app wrote counts, so a copy the person made isn't read as a move.
        for event in existing.filter({ written.isOwn($0.entry.span, item: CalendarEntry.itemId($0.entry.key)) }) + existing {
            let item = CalendarEntry.itemId(event.entry.key)
            if wanted.contains(item), kept[item] == nil { kept[item] = event }
        }
        delete = existing.filter { kept[CalendarEntry.itemId($0.entry.key)]?.id != $0.id }.map(\.id)
        for entry in desired {
            if let current = kept[CalendarEntry.itemId(entry.key)] {
                compare(entry, with: current.entry, event: current.id, written: written)
            } else {
                notFound(entry, others: !existing.isEmpty, written: written, reading: reading)
            }
        }
    }

    private mutating func compare(_ entry: CalendarEntry, with current: CalendarEntry, event: EventID, written: WrittenEvents) {
        let item = CalendarEntry.itemId(entry.key)
        var next = written.words(entry, over: current)
        next.isAllDay = false
        let isEdited = !entry.span.isSame(as: current.span) && !written.isOwn(current.span, item: item)
        let planChanged = written.items[item]?.times.map { !$0.isSame(as: entry.span) } ?? false
        if entry.span.isSame(as: current.span) || (isEdited && (current.canBeAWorkout || !planChanged)) {
            // The times stay as they are on the event.
            (next.start, next.end, next.isAllDay) = (current.start, current.end, current.isAllDay)
        }
        if isEdited, current.canBeAWorkout {
            edits.append(CalendarEdit(item: item, change: .moved(start: current.start, end: current.end)))
        }
        if current != next { update.append(Update(event: event, entry: next)) }
    }

    /// An event that isn't there. One never written, or whose time the plan changed since, is made, and so is one on a new
    /// calendar. Otherwise the person deleted it, once it has stayed away long enough for a reading that was cut short.
    private mutating func notFound(_ entry: CalendarEntry, others: Bool, written: WrittenEvents, reading: CalendarReading) {
        let item = CalendarEntry.itemId(entry.key)
        let planChanged = written.items[item]?.times.map { !$0.isSame(as: entry.span) } ?? false
        guard written.items[item] != nil, !planChanged, reading.isSameCalendar else {
            var new = entry
            new.notesKnown = true  // the event has no other notes
            create.append(new)
            return
        }
        // A clock set back starts the wait again.
        let since = min(written.missing?[item] ?? reading.now, reading.now)
        missing[item] = since
        if reading.now.timeIntervalSince(since) >= (others ? CalendarEdit.certainAfter : CalendarEdit.certainWhenEmptyAfter) {
            edits.append(CalendarEdit(item: item, change: .removed))
        }
    }
}

extension CalendarEdit {
    /// How long an event has to be missing before the person is taken to have deleted it, in seconds: with other events of
    /// the app still there, and with none, when the calendar may only be loading again.
    static let certainAfter: TimeInterval = 30
    static let certainWhenEmptyAfter: TimeInterval = 120
}
