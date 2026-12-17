import Foundation

/// One number about the body with what is usual for it, for the figures on
/// What I remember: sleep, resting heart rate, training load. Shown side by
/// side only when there are two or more; a lone one is said as its sentence.
struct BodyFigure: Identifiable, Equatable {
    /// "8.6 h", "49 bpm", "+14%"
    var value: String
    /// One line under the number: what it is and what is usual, "Sleep a night, usually 7.2 h".
    var caption: String
    /// The row behind it, for stopping it.
    var key: String

    var id: String { key }

    /// The figures the rows hold, in a fixed order; a row whose numbers can't be read gives none.
    static func figures(_ rows: [MemoryRow]) -> [BodyFigure] {
        func one(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(0...1))) }
        return ["sleep", "resting_hr", "load"].compactMap { kind in
            guard let row = rows.first(where: { $0.kind == kind && $0.isUsable }) else { return nil }
            func number(_ name: String) -> Double? { row.data[name]?.number }
            switch kind {
            case "sleep":
                guard let now = number("hours7d") else { return nil }
                return BodyFigure(
                    value: String(localized: "\(one(now)) h"),
                    caption: number("hours28d").map { String(localized: "Sleep a night, usually \(one($0)) h") } ?? String(localized: "Sleep a night"),
                    key: row.key)
            case "resting_hr":
                guard let now = number("bpm7d") else { return nil }
                return BodyFigure(
                    value: String(localized: "\(Int(now.rounded())) bpm"),
                    caption: number("bpm28d").map { String(localized: "Resting heart rate, usually \(Int($0.rounded()))") }
                        ?? String(localized: "Resting heart rate"), key: row.key)
            default:
                guard let ratio = number("ratioToUsual") else { return nil }
                let percent = Int(((ratio - 1) * 100).rounded())
                return BodyFigure(
                    value: percent == 0 ? String(localized: "Steady") : "\(percent > 0 ? "+" : "−")\(abs(percent))%",
                    caption: percent == 0 ? String(localized: "Training, about your usual") : String(localized: "Training against your usual"), key: row.key)
            }
        }
    }
}
