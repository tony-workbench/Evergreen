import Foundation

extension StandInAgent {
    /// Slot defense: every upcoming workout a busy time landed on, with where it could go. A meeting the person already
    /// answered about (`TickSnapshot.kept`) is no clash. Nothing is moved here.
    static func clashes(_ s: TickSnapshot, plan: [PlanItem], done: Set<String>, cal: Calendar) -> [MeetingClash] {
        // What is suggested for one workout is taken for the next, so two are never sent to the same time.
        var booked = plan
        var found: [MeetingClash] = []
        for item in plan where !done.contains(item.id) && item.slot.start > s.now {
            let meetings = s.busy.filter { meeting in
                meeting.start < item.slot.end && meeting.end > item.slot.start
                    && !s.kept.contains(MeetingClash.key(item.id, item.slot, meeting)) && !wasUndone(item, off: meeting, in: s.undone)
            }.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
            guard let first = meetings.first else { continue }
            let slot = defendedSlot(
                for: item, conflict: first, busy: s.busy, others: booked.filter { $0.id != item.id }, now: s.now, cal: cal)
            if let slot, let index = booked.firstIndex(where: { $0.id == item.id }) { booked[index].slot = slot }
            // The meeting's times are all that is kept of it.
            found.append(
                MeetingClash(item: item.id, slot: item.slot, meetings: meetings.map { Busy(start: $0.start, end: $0.end) }, proposed: slot))
        }
        return found
    }

    /// Whether an earlier build moved this workout off this meeting by itself and the person took that back: that is a
    /// "Keep it" too, while the workout is where they put it.
    private static func wasUndone(_ item: PlanItem, off meeting: Busy, in undone: [AgentAction]) -> Bool {
        let id = "\(AgentAction.meetingMovePrefix)\(item.id)-\(Int(meeting.start.timeIntervalSince1970))"
        return undone.contains { $0.id.text == id && $0.before == item.slot }
    }

    /// The earliest a defended workout may start, and the latest it may end,
    /// relative to when it was planned. The suggestion stays near the person's chosen time.
    static let defenseEarlier: TimeInterval = ClockUnits.hour
    static let defenseLater: TimeInterval = 1.5 * ClockUnits.hour
    /// A workout is never shrunk below this.
    static let shortestWorkout: TimeInterval = 15 * ClockUnits.minute
    /// A moved workout starts no sooner than this from now, so there is time to get ready for it.
    static let defenseNotice: TimeInterval = 15 * ClockUnits.minute
    /// The hours of the day a workout is moved within: never before six in the morning, over by ten at night.
    static let defenseHours = 6.0...22.0
    /// A shortened workout is a whole number of these long.
    static let shrinkStep: TimeInterval = 5 * ClockUnits.minute

    /// Where an upcoming workout could go when a busy
    /// time lands on it. Right after the conflict first, then right before. If
    /// neither fits at full length, it shrinks into the biggest free gap of at
    /// least 15 minutes. Nil when nothing nearby is free.
    static func defendedSlot(
        for item: PlanItem, conflict: Busy, busy: [Busy], others: [PlanItem], now: Date, cal: Calendar
    ) -> Slot? {
        let length = item.slot.end.timeIntervalSince(item.slot.start)
        let day = cal.startOfDay(for: item.slot.start)
        let earliest = max(
            item.slot.start.addingTimeInterval(-defenseEarlier),
            now.addingTimeInterval(defenseNotice),
            day.addingTimeInterval(defenseHours.lowerBound * ClockUnits.hour)
        )
        let latest = min(item.slot.end.addingTimeInterval(defenseLater), day.addingTimeInterval(defenseHours.upperBound * ClockUnits.hour))
        let blocks = (busy.map { ($0.start, $0.end) } + others.map { ($0.slot.start, $0.slot.end) })
            .sorted { $0.0 < $1.0 }

        func free(_ start: Date, _ end: Date) -> Bool {
            start >= earliest && end <= latest && !blocks.contains { $0.0 < end && $0.1 > start }
        }
        func slot(_ start: Date, _ end: Date) -> Slot {
            Slot(start: start, end: end, activityType: item.slot.activityType)
        }

        // Right after: step past every block in the way.
        var start = conflict.end
        while let block = blocks.first(where: { $0.0 < start.addingTimeInterval(length) && $0.1 > start }) {
            start = block.1
        }
        if free(start, start.addingTimeInterval(length)) {
            return slot(start, start.addingTimeInterval(length))
        }

        // Right before.
        var end = conflict.start
        while let block = blocks.last(where: { $0.0 < end && $0.1 > end.addingTimeInterval(-length) }) {
            end = block.0
        }
        if free(end.addingTimeInterval(-length), end) {
            return slot(end.addingTimeInterval(-length), end)
        }

        // Shrink into the biggest free gap nearby, as close to the planned start as it fits.
        var gaps: [(Date, Date)] = []
        var cursor = earliest
        for block in blocks where block.1 > cursor && block.0 < latest {
            if block.0 > cursor { gaps.append((cursor, block.0)) }
            cursor = max(cursor, block.1)
        }
        if cursor < latest { gaps.append((cursor, latest)) }
        guard let gap = gaps.max(by: { $0.1.timeIntervalSince($0.0) < $1.1.timeIntervalSince($1.0) }) else {
            return nil
        }
        let room = gap.1.timeIntervalSince(gap.0)
        let shorter = (min(room, length) / shrinkStep).rounded(.down) * shrinkStep
        guard shorter >= shortestWorkout else { return nil }
        let begin = min(max(item.slot.start, gap.0), gap.1.addingTimeInterval(-shorter))
        return slot(begin, begin.addingTimeInterval(shorter))
    }
}
