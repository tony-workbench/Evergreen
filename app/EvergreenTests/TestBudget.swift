import Foundation

@testable import Evergreen

/// A `BudgetClock` that stands still until the code under test waits, or the test lets time pass. A wait is over at once
/// and only written down, so a test about budgets gives the same answer on a busy machine as on an idle one.
final class TestBudget: @unchecked Sendable {
    private let lock = NSLock()
    private var instant = ContinuousClock().now
    private var waited: [Duration] = []
    private var step: Duration = .zero

    var now: ContinuousClock.Instant { lock.withLock { instant } }
    /// The waits asked for, in order.
    var waits: [Duration] { lock.withLock { waited } }
    /// What passes each time the clock is read: a service that takes long to answer.
    var each: Duration {
        get { lock.withLock { step } }
        set { lock.withLock { step = newValue } }
    }

    func pass(_ duration: Duration) { lock.withLock { instant += duration } }

    var clock: BudgetClock {
        BudgetClock(
            now: {
                self.lock.withLock {
                    defer { self.instant += self.step }
                    return self.instant
                }
            },
            sleep: { duration in
                self.lock.withLock {
                    self.waited.append(duration)
                    self.instant += duration
                }
            })
    }
}
