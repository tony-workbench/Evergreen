import Foundation
import os

/// A workout the person deleted from their calendar: it left the plan too, and Today says so until they say OK or put it back.
struct CalendarRemoval: Codable, Equatable, Identifiable {
    static let key = "calendar_removals"

    /// The plan item.
    let id: String
    let slot: Slot
    let taken: PlanStore.TakenOff

    static func all(in settings: UserDefaults) -> [CalendarRemoval] {
        guard let data = settings.data(forKey: key) else { return [] }
        return Logger.model.attempt("The workouts taken off the calendar couldn't be read") { try JSONDecoder().decode([CalendarRemoval].self, from: data) }
            ?? []
    }

    static func save(_ removals: [CalendarRemoval], in settings: UserDefaults) {
        guard !removals.isEmpty else { return settings.removeObject(forKey: key) }
        guard let data = Logger.model.attempt("The workouts taken off the calendar couldn't be kept", { try JSONEncoder().encode(removals) }) else { return }
        settings.set(data, forKey: key)
    }
}
