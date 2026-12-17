import BackgroundTasks
import Foundation
import UIKit
import os

/// The background refresh: a few times a day iOS wakes the app, and it runs
/// the same three checks as in the foreground (a calendar change on a
/// workout, rain, shoes) and posts their notifications. Each check says a
/// thing once, however often it runs.
enum Refresh {
    /// Listed in Info.plist under `BGTaskSchedulerPermittedIdentifiers`.
    static let taskId = "com.evergreentraining.app.refresh"
    /// Not sooner than this after the last one; iOS decides the real time.
    static let earliest: TimeInterval = 2 * ClockUnits.hour
    /// Of the time iOS leaves a refresh, this much is kept for what follows the AI's answer: the checks, the reminders and the save.
    static let keptBack: TimeInterval = 8
    /// More time left than this is no limit: iOS says so of an app that is open.
    static let mostTime: TimeInterval = 10 * ClockUnits.minute

    /// Asks iOS for the next refresh. Called when the app leaves the screen and at the start of each refresh.
    static func schedule(now: Date = Date()) {
        let request = BGAppRefreshTaskRequest(identifier: taskId)
        request.earliestBeginDate = nextBegin(after: now, calendar: .current)
        // Refused on a simulator and when Background App Refresh is off; the foreground checks still run.
        _ = Logger.model.attempt("The next background refresh wasn't scheduled") { try BGTaskScheduler.shared.submit(request) }
    }

    /// Two hours on, or Sunday 20:00 if that comes first, so the next week can be built without the app being opened.
    /// iOS still picks the moment; the "Your week ahead" notification opens the app, which builds the week if no refresh has.
    static func nextBegin(after now: Date, calendar: Calendar) -> Date {
        let usual = now.addingTimeInterval(earliest)
        let sundayEvening = DateComponents(hour: AppModel.weekAheadHour, minute: 0, weekday: AppModel.weekAheadWeekday)
        guard let sunday = calendar.nextDate(after: now, matching: sundayEvening, matchingPolicy: .nextTime) else { return usual }
        return min(usual, sunday)
    }

    /// What one refresh does. With the phone locked, the plan and Health can't be read: the checks stop early, and the next
    /// refresh or the phone being unlocked does the rest. The task is registered in `EvergreenApp` with `.backgroundTask(.appRefresh(Refresh.taskId))`.
    @MainActor
    static func run(_ model: AppModel) async {
        schedule()
        model.aiDeadline = deadline(remaining: UIApplication.shared.backgroundTimeRemaining, from: ContinuousClock().now)
        await ReadTries.$refreshEnd.withValue(model.aiDeadline) { await model.checkTriggers(foreground: false) }
        model.aiDeadline = nil
    }

    /// When the AI's answer, the forecast and Google's have to be there, from the time iOS says is left; nil when there is no limit.
    static func deadline(remaining: TimeInterval, from now: ContinuousClock.Instant) -> ContinuousClock.Instant? {
        guard remaining <= mostTime else { return nil }
        return now + .seconds(max(0, remaining - keptBack))
    }
}
