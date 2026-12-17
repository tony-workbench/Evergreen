import Foundation

/// What is wrong with the memory proposals a model gave, found before any of them is written.
struct ProposalProblems: Equatable, Sendable {
    /// One line for each, ready to send back to the model.
    var lines: [String] = []
    /// The engine's codes for them, for the log.
    var codes: [String] = []
    /// The answer as a whole can't be used, so applying it would write nothing.
    var unusable = false
}

/// A memory engine that can run its checks on proposals without writing.
protocol ProposalChecking: Sendable {
    /// Nil when the engine couldn't check; that is no fault of the proposals.
    func check(day: String, answer: JSONValue, now: Date) async -> ProposalProblems?
}

/// The bundle's `memoryDailyCheck`: it finds exactly what `memoryDailyApply` would refuse now.
extension EngineMemory: ProposalChecking {
    func check(day: String, answer: JSONValue, now: Date) async -> ProposalProblems? {
        let result = await engine.agentCall(
            "memoryDailyCheck", personaKey: personaKey,
            [
                "now": .string(LocalTime(now, in: timeZone).text), "day": .string(day), "proposals": answer,
            ])
        guard result.isOK, let rejected = result["rejected"]?.array else { return nil }
        return ProposalProblems(
            lines: rejected.compactMap { $0["fix"]?.string ?? $0["text"]?.string },
            codes: rejected.map { $0["code"]?.string ?? "rejected" },
            // A problem with the whole answer names no proposal.
            unusable: rejected.contains { $0["index"]?.number == nil })
    }
}
