import Foundation
import os

/// What Evergreen read from Apple Health: recent workouts and, per day, minutes
/// asleep and resting heart rate. Kept in Application Support so the app opens
/// with your last-read history before HealthKit answers.
struct HealthHistory: Codable, Equatable, Sendable {
    struct Day: Codable, Equatable, Sendable {
        /// The local day (start of day) the night ended or the reading was taken.
        var date: Date
        var sleepMin: Double?
        var restingHeartRate: Double?
    }

    var workouts: [Workout] = []
    var days: [Day] = []
    var readAt: Date?
    /// How the last reading of each kind went; nil for a history read before this was kept.
    var sources: [String: Reading]?

    /// The kinds read apart from each other, each of which can fail alone.
    enum Source: String, CaseIterable, Sendable { case workouts, sleep, restingHeartRate }

    struct Reading: Codable, Equatable, Sendable {
        /// `empty` also stands for "not allowed": Apple Health never says which reads were refused.
        enum State: String, Codable, Sendable { case read, empty, failed }
        var state: State
        /// Workouts, or days with a value.
        var count = 0

        /// Nil is a reading that failed.
        init(count: Int?) {
            state = count.map { $0 == 0 ? .empty : .read } ?? .failed
            self.count = count ?? 0
        }
    }

    /// This reading, with the values `old` had for each kind that couldn't be read this time, so a failed read never
    /// empties a good history. Only `old` days from this reading's first day on are taken.
    func keeping(_ old: HealthHistory, from first: Date) -> HealthHistory {
        let sleepFailed = sources?[Source.sleep.rawValue]?.state == .failed
        let restingFailed = sources?[Source.restingHeartRate.rawValue]?.state == .failed
        guard sleepFailed || restingFailed else { return self }
        var byDate = Dictionary(days.map { ($0.date, $0) }, uniquingKeysWith: { first, _ in first })
        for day in old.days where day.date >= first {
            var merged = byDate[day.date] ?? Day(date: day.date)
            if sleepFailed { merged.sleepMin = day.sleepMin }
            if restingFailed { merged.restingHeartRate = day.restingHeartRate }
            if merged.sleepMin != nil || merged.restingHeartRate != nil { byDate[day.date] = merged }
        }
        var kept = self
        kept.days = byDate.values.sorted { $0.date < $1.date }
        return kept
    }

    /// "workouts read 23, sleep failed, restingHeartRate empty", for the log: no values, only how each reading went.
    var sourcesText: String {
        guard let sources else { return "not known" }
        return Source.allCases.compactMap { source in
            sources[source.rawValue].map { "\(source.rawValue) \($0.state.rawValue)\($0.count > 0 ? " \($0.count)" : "")" }
        }.joined(separator: ", ")
    }

    /// The first day there's anything to plan from; nil when there's nothing.
    var historyStart: Date? { workouts.map(\.start).min() }

    // MARK: Cache

    static var cacheURL: URL {
        URL.applicationSupportDirectory.appending(path: "health-history.json")
    }

    /// The history kept from the last read. None kept yet (the first launch) is the usual empty start, not a fault.
    static func cached() -> HealthHistory {
        guard FileManager.default.fileExists(atPath: cacheURL.path(percentEncoded: false)) else { return HealthHistory() }
        return Logger.health.attempt("The kept Health history couldn't be read; it is read again from Apple Health") {
            try JSONDecoder.contract.decode(HealthHistory.self, from: Data(contentsOf: cacheURL))
        } ?? HealthHistory()
    }

    func saveToCache() {
        guard !UnitTests.running else { return }
        _ = Logger.health.attempt("The Health history couldn't be kept") {
            try KeptFile.write(JSONEncoder.contract.encode(self), to: Self.cacheURL)
        }
    }

    static func removeCache() {
        guard !UnitTests.running else { return }
        _ = Logger.health.attempt("The kept Health history couldn't be removed") { try KeptFile.remove(cacheURL) }
    }
}
