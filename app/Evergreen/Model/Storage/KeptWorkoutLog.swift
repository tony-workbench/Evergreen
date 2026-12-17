import Foundation
import os

/// The workout page's log as the store keeps it, in the run's `visitsData` column. Bytes that can't be read are kept as
/// they were beside the log, never written over.
struct KeptWorkoutLog: Codable, Equatable {
    /// What the column starts with once it holds the log. Anything else in it is from before, and nothing reads it.
    static let mark = Data("workout-log-1\n".utf8)

    var log = WorkoutLog()
    var unreadable: [Data] = []

    init() {}

    init(column: Data?) {
        guard let column, Self.isKept(in: column) else {
            self.init()
            return
        }
        self.init(json: Data(column.dropFirst(Self.mark.count)), as: KeptWorkoutLog.self) { $0 }
    }

    /// The log as it was kept before, in the settings.
    init(old: Data) {
        self.init(json: old, as: WorkoutLog.self) { log in
            var kept = KeptWorkoutLog()
            kept.log = log
            return kept
        }
    }

    private init<Saved: Decodable>(json: Data, as type: Saved.Type, _ kept: (Saved) -> KeptWorkoutLog) {
        if let saved = Logger.workout.attempt("The workout log couldn't be read; it is kept as it was", { try JSONDecoder().decode(type, from: json) }) {
            self = kept(saved)
        } else {
            unreadable = [json]
        }
    }

    static func isKept(in column: Data?) -> Bool { column?.starts(with: mark) == true }

    /// Nil when it couldn't be written as JSON, so the column stays as it is.
    var column: Data? {
        Logger.workout.attempt("The workout log couldn't be saved") { Self.mark + (try JSONEncoder().encode(self)) }
    }
}

/// An answer to a day's home workout that changes the log. Given on the lock screen, where the store can't be opened, it
/// waits in the settings and is put in the log once the phone is unlocked.
enum WorkoutAnswer: Codable, Equatable, Sendable {
    case skip(day: String, reason: String)
    case unskip(day: String)
    /// "I'm home" after "Skip today: I'm out": only that reason is taken back.
    case home(day: String)
    case doneAnotherWay(day: String)
    case undoAnotherWay(day: String)
    /// A time picked for the day; the time itself is kept in the settings (`ChosenSlot`).
    case pick(day: String)

    static let waitingKey = "workout_answers_waiting"

    func apply(to log: inout WorkoutLog) {
        switch self {
        case .skip(let day, let reason): log.skip(day, reason: reason)
        case .unskip(let day): log.skipped?.removeValue(forKey: day)
        case .home(let day): if log.skipped?[day] == "out" { log.skipped?.removeValue(forKey: day) }
        case .doneAnotherWay(let day): if !log.didHomeSession(on: day) { log.markDoneAnotherWay(day) }
        case .undoAnotherWay(let day): log.undoOtherWay(day)
        case .pick: break
        }
    }

    static func waiting(in settings: UserDefaults) -> [WorkoutAnswer] {
        guard let data = settings.data(forKey: waitingKey) else { return [] }
        return Logger.workout.attempt("The waiting answers couldn't be read") { try JSONDecoder().rows(WorkoutAnswer.self, from: data) } ?? []
    }

    func wait(in settings: UserDefaults) {
        let all = Self.waiting(in: settings) + [self]
        if let data = Logger.workout.attempt("An answer couldn't be kept", { try JSONEncoder().encode(all) }) { settings.set(data, forKey: Self.waitingKey) }
    }
}
