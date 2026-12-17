import Foundation

/// The rules behind the agent card, on the phone: which planned workouts
/// are done, and which ones a meeting landed on, with the nearest free time
/// to ask about (StandInAgent+SlotDefense.swift). They move nothing. No network.
struct StandInAgent {
    /// A window counts as missed 30 minutes after it ends, and a workout up to 30
    /// minutes late still finishes it.
    static let grace: TimeInterval = 30 * ClockUnits.minute
    /// A recorded workout shorter than this many minutes finishes nothing on the plan.
    static let shortestCounted = 10.0
    /// Two workouts of a type that share more than this part of the shorter one are one workout, recorded twice.
    static let sameWorkoutShare = 0.5

    func tick(_ s: TickSnapshot) -> TickResponse {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: s.timeZone) ?? .current

        let counted = Self.mergeDuplicates(s.workouts)
            .filter { $0.minutes >= Self.shortestCounted && $0.start <= s.now }
            .sorted { $0.start < $1.start }

        // Completions: each workout finishes the first open item that day whose
        // window hadn't already passed when the workout started.
        let plan = s.plan.sorted { $0.slot.start < $1.slot.start }
        var completions: [Completion] = []
        var done = Set<String>()
        for workout in counted {
            guard
                let item = plan.first(where: {
                    !done.contains($0.id)
                        && cal.isDate($0.slot.start, inSameDayAs: workout.start)
                        && $0.slot.end.addingTimeInterval(Self.grace) >= workout.start
                })
            else { continue }
            done.insert(item.id)
            completions.append(Completion(planItemId: PlanEntryID(item.id), workoutId: workout.id))
        }

        return TickResponse(clashes: Self.clashes(s, plan: plan, done: done, cal: cal), completions: completions)
    }

    /// Same-type workouts overlapping by more than half of the shorter one count
    /// once, keeping the longer.
    static func mergeDuplicates(_ workouts: [Workout]) -> [Workout] {
        var kept: [Workout] = []
        for workout in workouts.sorted(by: { $0.minutes > $1.minutes }) {
            let duplicate = kept.contains { other in
                guard other.activityType == workout.activityType else { return false }
                let overlap = min(other.end, workout.end).timeIntervalSince(max(other.start, workout.start))
                return overlap > min(other.minutes, workout.minutes) * ClockUnits.minute * sameWorkoutShare
            }
            if !duplicate { kept.append(workout) }
        }
        return kept
    }
}
