import Foundation
import os

/// How much the AI was used today: calls, web searches, and tokens in and out, for the evals that measure a model. The app itself
/// keeps and shows none of it.
actor AIUsage {
    struct Day: Codable, Equatable, Sendable {
        var day = ""
        /// Calls that were answered.
        var calls = 0
        var input = 0
        var output = 0
        /// Tokens the model spent thinking, billed like output.
        var thinking = 0
        /// Requests sent over the network: retries and refused ones too, so never fewer than `calls`.
        var requests = 0
        /// Web searches the service ran for an answer, billed on their own.
        var searches = 0
    }

    static let storeKey = "ai_usage"
    private let defaults: UserDefaults?
    private var today: Day

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        today =
            defaults?.data(forKey: Self.storeKey).flatMap { data in
                Logger.agent.attempt("Today's AI use couldn't be read; it counts from zero") { try JSONDecoder().decode(Day.self, from: data) }
            } ?? Day()
    }

    /// The tokens of one call: sent, answered, and spent thinking.
    struct Tokens: Sendable {
        var input: Int
        var output: Int
        var thinking = 0
    }

    /// One request is about to be sent.
    func countRequest(now: Date = Date()) {
        roll(now)
        today.requests += 1
        keep()
    }

    func count(_ tokens: Tokens, searches: Int = 0, now: Date = Date()) {
        roll(now)
        today.calls += 1
        today.input += tokens.input
        today.output += tokens.output
        today.thinking += tokens.thinking
        today.searches += searches
        keep()
    }

    private func keep() {
        guard let defaults else { return }
        defaults.set(Logger.agent.attempt("Today's AI use couldn't be kept") { try JSONEncoder().encode(today) }, forKey: Self.storeKey)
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

extension AIUsage.Day {
    /// Read field by field, so a day kept before a counter was added still counts.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func number(_ key: CodingKeys) -> Int { values.field(Int.self, key, log: .agent) ?? 0 }
        self.init(
            day: values.field(String.self, .day, log: .agent) ?? "", calls: number(.calls), input: number(.input),
            output: number(.output), thinking: number(.thinking), requests: number(.requests), searches: number(.searches))
    }
}
