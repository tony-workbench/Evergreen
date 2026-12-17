import Foundation
import os

/// How much the AI was used today: calls, and tokens in and out, for the evals that measure a model. The app itself
/// keeps and shows none of it.
actor AIUsage {
    struct Day: Codable, Equatable, Sendable {
        var day = ""
        var calls = 0
        var input = 0
        var output = 0
        /// Tokens the model spent thinking, billed like output.
        var thinking = 0
    }

    static let storeKey = "ai_usage"
    private let defaults: UserDefaults?
    private var today: Day

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        today = defaults?.data(forKey: Self.storeKey).flatMap { data in
            Logger.agent.attempt("Today's AI use couldn't be read; it counts from zero") { try JSONDecoder().decode(Day.self, from: data) }
        } ?? Day()
    }

    /// The tokens of one call: sent, answered, and spent thinking.
    struct Tokens: Sendable {
        var input: Int
        var output: Int
        var thinking = 0
    }

    func count(_ tokens: Tokens, now: Date = Date()) {
        roll(now)
        today.calls += 1
        today.input += tokens.input
        today.output += tokens.output
        today.thinking += tokens.thinking
        defaults?.set(Logger.agent.attempt("Today's AI use couldn't be kept") { try JSONEncoder().encode(today) }, forKey: Self.storeKey)
    }

    func day(now: Date = Date()) -> Day {
        roll(now)
        return today
    }

    private func roll(_ now: Date) {
        let day = now.formatted(.iso8601.year().month().day().dateSeparator(.dash))
        if today.day != day { today = Day(day: day) }
    }
}
