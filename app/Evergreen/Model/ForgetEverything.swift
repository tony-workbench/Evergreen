import Foundation

/// What "Forget everything" clears besides memory itself: every trace of the person's history the app keeps on the phone.
/// This is the one list; anything new that is kept about the person goes in here.
///
/// It stays: the rules and the switches in Settings, the AI key and the Google sign-in, what is still ahead on the plan
/// (and its events on the calendar), and that the first setup was done. Apple Health isn't the app's: its history is read
/// again while access is on.
@MainActor
enum KeptHistory {
    /// In the settings.
    static let settingsKeys = [
        // The week the rules made, what each day holds and how it went.
        HomeWeek.key, PlannedDays.key, AppModel.aiPicksKey, AppModel.homeFocusKey, AppModel.carriedKey,
        AppModel.checkedDayKey, AppModel.weekAheadKey, AppModel.rebuildPendingKey,
        ChosenSlot.key, ChosenSlot.oldKey, CalendarRemoval.key, AppModel.goingOutKey, AppModel.stayingHomeKey, AppModel.farDayKey,
        // Workouts: a session half done, answers that wait, and the log an earlier build kept here.
        WorkoutProgress.key, WorkoutAnswer.waitingKey, WorkoutLog.oldKey,
        // The week planned from memory, and when memory was last updated.
        WeekCache.storeKey, MemoryModel.lastUpdateKey,
        // What was looked up, shown and sent.
        KeptShoeAdvice.storeKey, AppModel.seenNotesKey, NotificationBudget.sentKey,
    ]
}

extension AppModel {
    /// How often the person has forgotten something since the app started: work that began before doesn't write after it.
    var forgetGeneration: Int { memoryModel.forgetGeneration }

    /// The app's part of "Forget everything". The other kept things: the workout log, the workouts and the past actions in
    /// the store (`PlanStore.forgetHistory`), the checks' files (`TriggerCenter.historyKeys`), the places found for events,
    /// the health history file, the Google events read, what was written on calendar events (those of what is still ahead stay
    /// while the calendar is on), and stores set aside as unreadable.
    func forgetHistory() {
        for key in KeptHistory.settingsKeys { settings.removeObject(forKey: key) }
        store.forgetHistory(now: now)
        triggers.forgetHistory()
        placeMemory.forget()
        placeMemoryKept = nil
        google.forgetReading()
        HealthHistory.removeCache()
        if onDevice, !UnitTests.running {
            Storage.removeUnreadable(olderThan: 0)
            // With the calendar on, the sync that follows keeps only what is still ahead.
            if calendarAccess != .on { WrittenEvents.remove() }
        }

        // A filling or a reading still under way finds its count out of date and changes nothing.
        homeWeekFills += 1
        busyReads += 1
        dayKindReads += 1
        workoutLog = WorkoutLog()
        homeWeek = nil
        homeWeekContent = [:]
        homeWeekReasons = [:]
        homeWeekNote = nil
        response = nil
        placement = nil
        lastDecline = nil
        rejectedBasis = nil
        shoeAdvice = nil
        shoeCardPutOff = false
        notesShownNow = []
        closedMovements = nil
        clashNote = nil
        calendarRemovals = []
        fallbacks = [:]
        activity = []
        save()
    }
}
