import HealthKit
import os

/// How far the person has run since a day.
protocol RunningDistanceReading: Sendable {
    /// Kilometres; nil when it can't be read now.
    func runningKm(since start: Date, until now: Date) async -> Double?
}

/// Apple Health's running workouts since the shoes were started, however long
/// ago: the same read permission as the rest (workouts and walking + running
/// distance), nothing new to ask for.
struct HealthRunningDistance: RunningDistanceReading {
    func runningKm(since start: Date, until now: Date) async -> Double? {
        guard HKHealthStore.isHealthDataAvailable() else { return nil }
        let window = HKQuery.predicateForSamples(withStart: start, end: now)
        let running = HKQuery.predicateForWorkouts(with: .running)
        let query = HKSampleQueryDescriptor(
            predicates: [.workout(NSCompoundPredicate(andPredicateWithSubpredicates: [window, running]))],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        do {
            return ShoeLog.km(try await query.result(for: Permissions.healthStore).map(HealthReader.workout), since: start, until: now)
        } catch {
            Logger.health.failed("The distance on the shoes couldn't be read", error)
            return nil
        }
    }
}
