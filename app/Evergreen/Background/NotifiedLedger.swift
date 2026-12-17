import Foundation

/// What has already been said, so nothing is said twice: one key per event,
/// session and day ("rain|plan-me-2026-11-22-running|2026-11-22").
@MainActor
struct NotifiedLedger {
    static let storeKey = "notified"
    /// Keys older than this are dropped; nothing that old can come up again.
    static let keep: TimeInterval = 45 * ClockUnits.day

    let store: any TriggerStore

    /// Keeps that this was said, once its notification was really sent.
    func markSaid(_ key: String, now: Date) {
        var seen = store.value([String: Date].self, for: Self.storeKey) ?? [:]
        seen = seen.filter { now.timeIntervalSince($0.value) < Self.keep }
        seen[key] = seen[key] ?? now
        store.save(seen, for: Self.storeKey)
    }

    func contains(_ key: String) -> Bool {
        store.value([String: Date].self, for: Self.storeKey)?[key] != nil
    }
}
