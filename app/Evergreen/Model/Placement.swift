import Foundation

/// A calendar preview waiting for the person: what the calendar engine
/// proposes for an accepted session or a typed request. Nothing is written
/// until they confirm.
struct Placement: Equatable, Sendable {
    /// The suggestion it is for; nil when it came from "Ask Evergreen".
    var sessionKey: String?
    var result: CalendarResult
    /// One more line under the preview, such as that only the first of two requests was done.
    var note: String? = nil
    /// The open suggestion a sentence moves, resizes or skips, as if it were planned; Confirm adds it as shown, or turns it down.
    var suggested: PlanItem? = nil
}

/// What a preview was made from. When the calendar or the plan changed since, the preview is out of date.
struct PlacementBasis: Equatable, Sendable {
    var busy: [Busy]
    var plan: [PlanItem]

    /// Whether something now stands in the way of `block` that wasn't there when the preview was made: a meeting or another
    /// workout at its time, or the workout it changes was moved or taken off meanwhile.
    func isTaken(_ block: PreviewBlock, busy now: [Busy], plan current: [PlanItem]) -> Bool {
        func item(in plan: [PlanItem]) -> PlanItem? { plan.first { $0.id == block.id.text || $0.id == block.sessionId?.text } }
        if let before = item(in: plan), item(in: current)?.slot != before.slot { return true }
        guard block.status != "cancelled", block.allDay != true, let start = block.start.date, let end = block.end.date else { return false }
        func isInTheWay(_ from: Date, _ to: Date) -> Bool { from < end && to > start }
        let meeting = now.contains { new in isInTheWay(new.start, new.end) && !busy.contains { $0.start == new.start && $0.end == new.end } }
        let workout = current.contains { new in
            new.id != block.id.text && new.id != block.sessionId?.text && isInTheWay(new.slot.start, new.slot.end) && !plan.contains(new)
        }
        return meeting || workout
    }
}
