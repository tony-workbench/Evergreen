import Foundation

/// A meeting that landed on a planned workout, and the time the rules suggest instead. It is only a question: the workout
/// stays where it is until the person says yes (`AppModel+Clashes.swift`).
struct MeetingClash: Hashable, Identifiable, Sendable {
    let item: String
    /// The workout as it is planned.
    let slot: Slot
    /// Every meeting on it that the person hasn't answered about, the earliest first.
    let meetings: [Busy]
    /// The nearest free time, shorter when it doesn't fit at full length. Nil when nothing near is free.
    let proposed: Slot?

    /// The same clash however often it is looked at: another time for the workout or a meeting makes it a new one.
    var id: String { meetings.map(key).joined(separator: ";") }

    /// The clash with the time it proposes: a yes counts for this time only.
    var offer: String { id + Self.offers + (proposed.map { Self.text($0.start, $0.end) } ?? Self.noTime) }

    /// What "Keep it" remembers, one for each meeting.
    var keys: [String] { meetings.map(key) }

    private func key(_ meeting: Busy) -> String { Self.key(item, slot, meeting) }

    /// One workout at its time and one meeting at its time.
    static func key(_ item: String, _ slot: Slot, _ meeting: Busy) -> String {
        "\(place(item, slot))|\(text(meeting.start, meeting.end))"
    }

    /// One workout at its time.
    static func place(_ item: String, _ slot: Slot) -> String { "\(item)|\(text(slot.start, slot.end))" }

    private static func text(_ start: Date, _ end: Date) -> String { "\(Int(start.timeIntervalSince1970))-\(Int(end.timeIntervalSince1970))" }

    private static let offers = ">"
    private static let noTime = "none"

    /// Whether an offer names a time to move to.
    static func hasTime(_ offer: String) -> Bool { !offer.hasSuffix(offers + noTime) }

    /// The clash an offer is about.
    static func id(ofOffer offer: String) -> String { offer.components(separatedBy: offers).first ?? offer }
}
