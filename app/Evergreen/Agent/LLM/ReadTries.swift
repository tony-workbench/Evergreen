import Foundation

/// Reading from a service that sometimes doesn't answer (Google Calendar, the forecast), with the same tries as the AI's
/// (`Retry`): three at most, each wait longer than the last and spread a little, and only for trouble that may be gone a
/// moment later. All tries and waits together stay within `budget`, and in a background refresh within the time it has left.
struct ReadTries: Sendable {
    /// The wait before the second try; the third waits longer.
    var pause: Duration
    var budget: Duration
    var jitter: @Sendable () -> Double
    var clock: BudgetClock
    /// Set by `sharingBudget`: when all the reads it is for have to be done.
    private(set) var end: ContinuousClock.Instant?

    /// When the background refresh running now has to be done; nil outside of one. It holds for every read made in it.
    @TaskLocal static var refreshEnd: ContinuousClock.Instant?

    init(
        pause: Duration = .milliseconds(500), budget: Duration = .seconds(30), jitter: @escaping @Sendable () -> Double = Retry.randomly,
        clock: BudgetClock = BudgetClock()
    ) {
        self.pause = pause
        self.budget = budget
        self.jitter = jitter
        self.clock = clock
    }

    /// The same tries with one budget, from now, for every read made with them: the pages of one reading.
    func sharingBudget() -> ReadTries {
        var shared = self
        shared.end = clock.now() + budget
        return shared
    }

    /// `read` is given the seconds left for it: none or less when the time is up, and then it asks for nothing.
    func run<Value: Sendable, Failure: Error>(
        mayPass: @Sendable (Failure) -> Bool, _ read: @Sendable (_ left: TimeInterval) async throws(Failure) -> Value
    ) async throws(Failure) -> Value {
        let end = [clock.now() + budget, end, Self.refreshEnd].compactMap(\.self).min() ?? clock.now()
        var wait = pause
        var attempt = 1
        while true {
            do throws(Failure) {
                return try await read(clock.now().duration(to: end).inSeconds)
            } catch {
                let next = wait * jitter()
                guard attempt < Retry.tries, mayPass(error), !Task.isCancelled, clock.now() + next < end else { throw error }
                try? await clock.sleep(next)
                guard !Task.isCancelled else { throw error }
                wait = wait * Retry.growth
                attempt += 1
            }
        }
    }
}
