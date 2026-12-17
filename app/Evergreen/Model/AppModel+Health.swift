import Foundation
import os

/// Reading Apple Health again.
extension AppModel {
    /// Reads Apple Health again (on launch and when the app comes forward, for
    /// the person's own week) and re-plans when anything changed. Sleep or the heart rate failing alone keeps the values
    /// read before, and `health.sources` says how each reading went. A reading that ends after "Forget everything" isn't kept.
    func refreshHealth() async {
        openWhatWasLocked()
        guard onDevice, healthReader.isAvailable else { return }
        // A locked phone can't read Health: nothing is replaced by an empty read then, or after any failed one.
        guard deviceUnlocked else { return }
        let generation = forgetGeneration
        let asked = now
        let answer = await healthReader.read(now: asked, calendar: calendar)
        guard generation == forgetGeneration else { return }
        guard let answer else {
            health.sources?[HealthHistory.Source.workouts.rawValue] = HealthHistory.Reading(count: nil)
            return
        }
        let read = answer.keeping(health, from: HealthReader.firstSummaryDay(now: asked, calendar: calendar))
        let changed = read.workouts != health.workouts || read.days != health.days
        let wasDone = homeDoneToday
        health = read
        read.saveToCache()
        Logger.health.notice("Apple Health was read: \(read.sourcesText, privacy: .public)")
        if changed, persona.isReal { await tick() }
        if wasDone { await week.planTodayAgain() }
    }
}
