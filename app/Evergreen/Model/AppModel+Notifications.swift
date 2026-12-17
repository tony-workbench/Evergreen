import Foundation

/// The notifications: what the next one is about, whether they are allowed, and planning them again after a change.
extension AppModel {
    /// The next workout that isn't done or missed yet. One added before its day turned into a day out isn't announced.
    var nextWorkout: PlanItem? {
        plan.first { completion(for: $0) == nil && !isMissed($0) && $0.slot.end > now && !isDayOut($0.slot.start) }
    }

    /// Onboarding's notifications step.
    func requestNotificationAccess() async {
        await notifier.requestAccess()
        await refreshNotifications()
    }

    func refreshNotifications() async {
        await notifier.refreshAccess()
        notificationAccess = notifier.access
        await scheduleNotifications()
    }

    /// Plans every reminder again. Locked (a button pressed on the lock screen after a background launch), the plan and
    /// Health in hand may not be the real ones, so only the day-at-home reminders of `day`, the day the button was about,
    /// are planned again; the rest waits for the phone to be unlocked.
    func scheduleNotifications(day: String? = nil) async {
        guard onDevice else { return }
        guard deviceUnlocked else {
            if let day { await scheduleHomeNotifications(day: day) }
            return
        }
        // A day out has no reminders: the person said they're out, or the phone was far from home when the app opened.
        // A session on a day at home has reminders of its own (AppModel+Reminders.swift), not the one 30 minutes before.
        await notifier.scheduleReminders(for: keptOtherReminders, now: now, calendar: calendar)
        await scheduleHomeNotifications()
        await notifier.scheduleWeekAhead(userRules.isOn)
    }
}
