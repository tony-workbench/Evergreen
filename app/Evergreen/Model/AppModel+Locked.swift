import Foundation
import os

/// What the app does with its files locked. The store, memory, the health history and the other kept files are locked with
/// the phone (complete protection), so a launch in the background, or a button on the lock screen, can't read or write
/// them. Nothing is replaced then: the app runs on an empty store in memory, the checks stop early, and what the person
/// answered on the lock screen waits in the settings. `openWhatWasLocked` catches up when the phone is unlocked, or at the
/// next thing the app does.
extension AppModel {
    /// Whether the files the phone locks can be used now; a throwaway model has none.
    var canReadKept: Bool { !onDevice || deviceUnlocked }

    /// Opens what couldn't be opened while the phone was locked and puts in what waited. Does nothing when nothing waits.
    func openWhatWasLocked() {
        guard onDevice, deviceUnlocked else { return }
        asking.readKeyAgain()
        if store.isStandIn {
            let opened = openStore()
            let made = workoutLog
            guard !opened.isStandIn, store.open(opened.container, today: calendar.startOfDay(for: now), calendar: calendar) else { return }
            Logger.model.notice("The phone was unlocked and the store opened")
            openedSavedStore()
            if made != WorkoutLog() {
                workoutLog.takeOver(made)
                store.keep(workoutLog)
                save()
            }
            triggers.readAgain()
        }
        if memoryModel.memory == nil, !UnitTests.running { memoryModel.open(MemoryEngine.standard()) }
        takeWaitingAnswers()
        if store.isUnsaved { save() }
    }

    /// The answers given on the lock screen go into the log, and a time picked there moves its session.
    private func takeWaitingAnswers() {
        let waiting = WorkoutAnswer.waiting(in: settings)
        guard !waiting.isEmpty else { return }
        for answer in waiting { answer.apply(to: &workoutLog) }
        store.keep(workoutLog)
        // Gone from the settings only once the store has them. Putting them in twice changes nothing.
        guard store.save() else { return }
        settings.removeObject(forKey: WorkoutAnswer.waitingKey)
        for case .pick(let day) in waiting { moveToPickedTime(day) }
    }

    /// The session of a day on the plan moves to the time picked for it, or to its usual one when none is.
    func moveToPickedTime(_ day: String) {
        let clock = pickedTimes[day] ?? homeWeek?.day(day)?.first?.clock
        guard let target = clock.flatMap({ WorkoutReminders.date(day, clock: $0, calendar: calendar) }), target > now,
            let item = homeSessionItem(day), item.slot.start != target
        else { return }
        move(item, to: target)
    }

    /// An answer that changes the workout log, kept in the store; it also waits in the settings while the store can't be
    /// written: on the lock screen, or on a stand-in.
    func take(_ answer: WorkoutAnswer) {
        openWhatWasLocked()
        answer.apply(to: &workoutLog)
        if !canReadKept || store.isStandIn { answer.wait(in: settings) }
        keepWorkoutLog()
    }

    func keepWorkoutLog() {
        store.keep(workoutLog)
        store.save(toDisk: canReadKept)
    }

    /// Said while a change couldn't be written to the phone; nil when all is saved.
    var storeProblem: String? {
        store.saveFailed || (store.isStandIn && canReadKept)
            ? String(localized: "I couldn’t save your last change on this phone. It’s still here, and I’ll try again. Check that your iPhone has free space.")
            : nil
    }

    /// Said while the plan couldn't be written to the calendar; the next change tries again.
    var calendarProblem: String? {
        store.calendarWrite == .failed
            ? String(localized: "Your plan is here, but I couldn’t write it to your calendar. I’ll try again with the next change.") : nil
    }
}
