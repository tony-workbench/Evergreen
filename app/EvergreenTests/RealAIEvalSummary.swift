import Foundation
import Testing
import UIKit

@testable import Evergreen

/// What a section of the real-model eval came to, and what was measured: the service, the model, the code and the device.
extension RealAIEval {
    struct Summary: Sendable {
        var section: String
        var passed: Int
        var total: Int
        var fallbacks: Int
        var target: Double
        /// At most this share of cases may have needed the fallback.
        var fallbackLimit: Double
        /// How long each case took that passed on the model's own answer, in milliseconds. A failed case or a fallback
        /// isn't the time of a good answer, so it is counted in `passed` and `fallbacks` and left out here.
        var times: [Int] = []
        /// Whether a person waits for this answer on screen; then the times are held against `waitTarget`.
        var isWaitedFor = false

        /// The longest a typed sentence should take to be understood, in milliseconds: on average, and for 95 in 100.
        static let waitTarget = 3500
        /// With fewer timed cases than this the percentiles say little: at 20 the 95th is the second longest, below it the longest.
        static let enoughTimes = 20

        /// The nearest-rank percentile: the smallest time that at least this share of the cases don't go over.
        func percentile(_ p: Double) -> Int {
            let sorted = times.sorted()
            guard !sorted.isEmpty else { return 0 }
            return sorted[min(sorted.count, max(1, Int((Double(sorted.count) * p).rounded(.up)))) - 1]
        }

        /// How many of the timed cases took longer than a person should wait.
        var slow: Int { times.count { $0 > Self.waitTarget } }
        var mean: Int { times.isEmpty ? 0 : times.reduce(0, +) / times.count }
        var passRate: Double { total == 0 ? 1 : Double(passed) / Double(total) }
        var fallbackRate: Double { total == 0 ? 0 : Double(fallbacks) / Double(total) }
        /// The times are reported beside this, not part of it: they are the network's and the service's as much as the app's.
        var holds: Bool { passRate >= target && fallbackRate <= fallbackLimit }
        var isQuickEnough: Bool { mean <= Self.waitTarget && percentile(0.95) <= Self.waitTarget }

        var line: String {
            "EVAL \(section) SUMMARY passed \(passed) of \(total) (\(Self.percent(passRate))%, target \(Self.percent(target))%), fallbacks \(fallbacks) (\(Self.percent(fallbackRate))%, limit \(Self.percent(fallbackLimit))%)\(timing)"
        }

        private var timing: String {
            guard !times.isEmpty else { return ", no case timed" }
            var said =
                ", timed \(times.count) of \(total): mean \(mean)ms p50 \(percentile(0.5))ms p95 \(percentile(0.95))ms, \(slow) over \(Self.waitTarget)ms"
            if times.count < Self.enoughTimes { said += " (diagnostic only: under \(Self.enoughTimes) times, so p95 is the longest one)" }
            if isWaitedFor { said += ", waiting target \(Self.waitTarget)ms \(isQuickEnough ? "met" : "MISSED")" }
            return said
        }

        private static func percent(_ rate: Double) -> Int { Int((rate * 100).rounded()) }
    }

    /// The line a saved log starts with, so a result can be tied to what it measured. The commit comes from the script.
    @MainActor
    static func header(service: String, model: String) -> String {
        let environment = ProcessInfo.processInfo.environment
        let prompts = Prompt.all.map { "\($0.name) \($0.version)" }.joined(separator: ", ")
        return
            "EVAL with service=\(service) model=\(model) commit=\(environment["EVAL_COMMIT"] ?? "unknown") date=\(Date().formatted(.iso8601)) device=\"\(environment["SIMULATOR_DEVICE_NAME"] ?? UIDevice.current.model), \(UIDevice.current.systemName) \(UIDevice.current.systemVersion)\"\nEVAL prompts \(prompts)"
    }

    /// One tiny question before the long run: a refused key, a spent limit or a wrong model shows here and costs next to nothing.
    static func problem(with model: any LanguageModel) async -> ModelFailure? {
        do {
            _ = try await model.reply(
                to: ModelRequest(
                    model: AIModels.standard, system: "Answer with OK.", messages: [["role": "user", "content": "OK?"]], maxOutput: 200, timeout: 30,
                    effort: "low"))
            return nil
        } catch {
            return error
        }
    }

    // MARK: An ordinary shoe search

    /// The search as the app asks for it: one request that searches the web, shoes that can be shown, and the search's
    /// own https pages. Skipped for a service that can't search.
    static func shoeSearch(_ model: any LanguageModel, quiet: Bool = false, usage: AIUsage? = nil) async -> Summary {
        let status = ShoeStatus(log: ShoeLog(name: "Ghost 16", startedOn: Date(timeIntervalSince1970: 0)), km: 652)
        let started = ContinuousClock().now
        let before = await usage?.day()
        let advice = await ShoeSearch.advice(
            for: .init(status: status, habit: RunningHabit(weeklyKm: 30, longestKm: 14)), model: model, modelId: AIModels.standard)
        let took = ms(since: started)
        var why: [String] = []
        if let advice {
            if advice.links.isEmpty { why.append("no page from the search") }
            if advice.links.contains(where: { $0.url.scheme != "https" }) { why.append("a page that isn't https") }
        } else {
            why.append("no advice")
        }
        if let usage, let before {
            let now = await usage.day()
            // One question; the service may look up more than one thing for it.
            if now.calls - before.calls != 1 { why.append("\(now.calls - before.calls) answers for one question") }
            if now.searches == before.searches { why.append("the web wasn't searched") }
        }
        if !quiet {
            print(
                "EVAL shoes \(why.isEmpty ? "PASS" : "FAIL") Ghost 16 at 652 km links=\(advice?.links.count ?? 0) \(took)ms\(await spent(usage, since: before))\(why.isEmpty ? "" : ": " + why.joined(separator: "; "))"
            )
        }
        return Summary(
            section: "shoes", passed: why.isEmpty ? 1 : 0, total: 1, fallbacks: advice == nil ? 1 : 0, target: 1.0, fallbackLimit: 1.0,
            times: why.isEmpty ? [took] : [])
    }
}

/// The arithmetic of the eval's summaries, which need no model.
struct RealAIEvalSummaryTests {
    private func summary(_ times: [Int]) -> RealAIEval.Summary {
        RealAIEval.Summary(section: "x", passed: times.count, total: times.count, fallbacks: 0, target: 1, fallbackLimit: 0, times: times, isWaitedFor: true)
    }

    @Test func percentilesAreNearestRank() {
        #expect(summary([10, 20, 30, 40]).percentile(0.5) == 20 && summary([10, 20, 30]).percentile(0.5) == 20)
        #expect(
            summary(Array(1...20)).percentile(0.95) == 19 && summary(Array(1...19)).percentile(0.95) == 19 && summary(Array(1...100)).percentile(0.95) == 95)
        #expect(summary([7]).percentile(0.5) == 7 && summary([]).percentile(0.95) == 0)
    }

    @Test func theLineSaysHowManyWereTimedAndWhenThatIsTooFew() {
        #expect(summary([10, 20, 30]).line.contains("timed 3 of 3") && summary([10, 20, 30]).line.contains("diagnostic only"))
        #expect(!summary(Array(1...20)).line.contains("diagnostic only") && summary([]).line.contains("no case timed"))
        #expect(summary([3000, 3400]).line.contains("met") && summary([1000, 3600]).line.contains("MISSED"))
        #expect(summary([3500, 3501, 9000]).line.contains("2 over 3500ms") && summary([3400]).line.contains("0 over 3500ms"))
        // Slow answers are reported; they don't fail the section.
        #expect(summary([9000]).holds)
    }
}
