import Foundation

/// One row of the memory table. `key` is opaque: nothing reads meaning out
/// of it. What a reader needs is in `data`, by `kind`.
struct MemoryRow: Codable, Equatable, Sendable {
    var memoryId: MemoryID
    var key: String
    /// Names the memory this row is a version of.
    var slot: String
    /// routine, body, load, response, gear or goal.
    var group: String
    /// usual_slot, weekly_volume, load, sleep, resting_hr, mix, response, gear, goal or training_place.
    var kind: String
    /// The row as one plain sentence.
    var statement: String
    var data: JSONValue
    /// saved, confirmed, rejected and the rest of `ContractValues.RowState`.
    var state: String
    var confidence: Double
    /// The day it has held since.
    var since: String
    /// When it last changed: a day, or a time.
    var updated: String

    /// Only saved and confirmed rows are planned from.
    var isUsable: Bool { state == "saved" || state == "confirmed" }
    var isRejected: Bool { state == "rejected" }
}

extension MemoryRow {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            memoryId: try values.decode(MemoryID.self, forKey: .memoryId),
            key: try values.decode(String.self, forKey: .key),
            slot: try values.decode(String.self, forKey: .slot),
            group: try values.word(.group, from: ContractValues.RowGroup.self),
            kind: try values.word(.kind, from: ContractValues.RowKind.self),
            statement: try values.decode(String.self, forKey: .statement),
            data: try values.decode(JSONValue.self, forKey: .data),
            state: try values.word(.state, from: ContractValues.RowState.self),
            confidence: try values.checked(.confidence, "not from 0 to 1") { (0...1).contains($0) },
            since: try values.checked(.since, "not a day", Self.isDayOrUnknown),
            updated: try values.checked(.updated, "not a day", Self.isDayOrUnknown))
        // A row still waiting for "Is this right?" is the app's own, made from a proposal.
        if state != ContractValues.RowState.review.rawValue, !ContractValues.fits(data, kind: kind) { throw values.refusal(.data, "not what this kind holds") }
    }
    /// A day, or nothing for a row that waits to be confirmed and has no days yet.
    private static func isDayOrUnknown(_ text: String) -> Bool { text.isEmpty || ContractValues.isDay(text) }
}
