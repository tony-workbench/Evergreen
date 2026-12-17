import Foundation
import Testing
import os

@testable import Evergreen

/// What happens when an AI service doesn't answer: up to three tries for trouble that may pass, longer waits each time,
/// one budget for all of it, and never a second try of something refused. A scripted network; nothing is sent.
struct RetryTests {
    typealias Answer = ScriptedNetwork.Answer
    static let ok = Answer(status: 200, body: GeminiClientTests.ok)

    /// A client that waits a millisecond and then 2.5, with nothing random in it.
    static func client(_ answers: [Answer], usage: AIUsage? = nil, budget: TestBudget = TestBudget()) -> (GeminiClient, ScriptedNetwork.Script) {
        let network = ScriptedNetwork.session(answers)
        var client = GeminiClient(key: GeminiClientTests.key, session: network.session, usage: usage)
        client.retryDelay = .milliseconds(1)
        client.quickRetryDelay = .milliseconds(1)
        client.jitter = { 1 }
        client.clock = budget.clock
        return (client, network.script)
    }

    /// The step a person waits on: sorting a sentence.
    static var quick: ModelRequest {
        var request = GeminiClientTests.request(schema: Router.schema, effort: "low")
        request.timeout = Router.quick
        return request
    }

    @Test(arguments: [408, 429, 499, 500, 502, 503, 504]) func aPassingFailureIsTriedAgain(status: Int) async throws {
        let (client, network) = Self.client([.init(status: status, body: "{}"), Self.ok])
        #expect(try await client.reply(to: Self.quick).text == "Hello.")
        #expect(network.requests.count == 2)
    }

    @Test func threeTriesAtMostAndTheFirstFailureIsTheOneReported() async throws {
        // The third try may still answer.
        var (client, network) = Self.client([.init(status: 500, body: "{}"), .timedOut, Self.ok])
        #expect(try await client.reply(to: Self.quick).text == "Hello." && network.requests.count == 3)
        (client, network) = Self.client([.init(status: 429, body: "{}"), .init(status: 502, body: "{}"), .init(status: 503, body: "{}"), Self.ok])
        await #expect(throws: ModelFailure.limited) { try await client.reply(to: Self.quick) }
        #expect(network.requests.count == 3)
        // The same for a step behind the screen.
        (client, network) = Self.client([.init(status: 503, body: "{}"), .init(status: 503, body: "{}"), .init(status: 503, body: "{}"), Self.ok])
        await #expect(throws: ModelFailure.unavailable) { try await client.reply(to: GeminiClientTests.request()) }
        #expect(network.requests.count == 3)
    }

    @Test func aRequestThatTimesOutAndNoNetworkAreBothUnreachable() async throws {
        var (client, network) = Self.client([.timedOut, .timedOut, .timedOut])
        await #expect(throws: ModelFailure.unreachable) { try await client.reply(to: Self.quick) }
        #expect(network.requests.count == 3)
        (client, network) = Self.client([])
        await #expect(throws: ModelFailure.unreachable) { try await client.reply(to: Self.quick) }
        #expect(network.requests.count == 3 && AppModel.plain(.unreachable) == "I couldn’t reach your AI just now. Try again in a moment.")
        (client, network) = Self.client([.timedOut, Self.ok])
        #expect(try await client.reply(to: Self.quick).text == "Hello.")
        // An answer that can't be read isn't trouble on the way: it is not asked for again.
        (client, network) = Self.client([.init(status: 200, body: "not json"), Self.ok])
        await #expect(throws: ModelFailure.unreadable) { try await client.reply(to: Self.quick) }
        #expect(network.requests.count == 1)
    }

    @Test(arguments: [(401, ModelFailure.keyRefused), (403, .keyRefused), (402, .limited), (400, .invalid("The request was refused (400)."))])
    func aRefusalIsNeverTriedAgain(status: Int, failure: ModelFailure) async throws {
        var (client, network) = Self.client([.init(status: status, body: "{}"), Self.ok])
        await #expect(throws: failure) { try await client.reply(to: Self.quick) }
        #expect(network.requests.count == 1)
        // Also when it comes after a blip: it is reported as itself.
        (client, network) = Self.client([.init(status: 503, body: "{}"), .init(status: status, body: "{}"), Self.ok])
        await #expect(throws: failure) { try await client.reply(to: Self.quick) }
        #expect(network.requests.count == 2)
    }

    @Test func theWaitsGrowAndAreSpreadALittle() async throws {
        #expect(Retry.tries == 3 && Retry.growth == 2.5 && Retry.spread.contains(1))
        for _ in 0..<50 { #expect(Retry.spread.contains(Retry.randomly())) }
        let gemini = GeminiClient(key: "k")
        let chat = ChatClient(connection: .init(service: .fal), key: "k")
        // Behind the screen 2 seconds and then 5; for a person waiting, a fraction of that.
        #expect(
            gemini.retryDelay == .seconds(2) && chat.retryDelay == .seconds(2) && gemini.quickRetryDelay < .seconds(1) && chat.quickRetryDelay < .seconds(1))
        // 40 ms, then 100.
        let budget = TestBudget()
        var (client, _) = Self.client([.init(status: 503, body: "{}"), .init(status: 503, body: "{}"), Self.ok], budget: budget)
        client.quickRetryDelay = .milliseconds(20)
        client.jitter = { 2 }
        _ = try await client.reply(to: Self.quick)
        #expect(budget.waits == [.milliseconds(40), .milliseconds(100)])
    }

    @Test func allTriesShareOneBudgetAndNoneIsMadeWithoutTimeLeft() async throws {
        // Each try has the step's own limit, or what is left of the budget when that is less.
        var (client, network) = Self.client([.init(status: 503, body: "{}"), .init(status: 503, body: "{}"), Self.ok])
        _ = try await client.reply(to: Self.quick)
        #expect(network.requests.map(\.timeout).allSatisfy { $0 <= Router.quick && $0 >= GeminiClient.shortestRetry })
        #expect(GeminiClient.quickBudget == 12 && Router.quick < GeminiClient.quickBudget && GeminiClient.longBudget == 120)
        // A wait that would use the budget up is not waited.
        (client, network) = Self.client([.init(status: 503, body: "{}"), Self.ok])
        client.quickRetryDelay = .seconds(10)
        await #expect(throws: ModelFailure.unavailable) { try await client.reply(to: Self.quick) }
        #expect(network.requests.count == 1)
        // Nor is one tried after a first try that took nearly all of it.
        let slow = TestBudget()
        (client, network) = Self.client([.init(status: 503, body: "{}"), Self.ok], budget: slow)
        slow.each = .seconds(5)
        await #expect(throws: ModelFailure.unavailable) { try await client.reply(to: Self.quick) }
        #expect(network.requests.count == 1)
        // The same for a request with a deadline of its own.
        let budget = TestBudget()
        (client, network) = Self.client([.init(status: 503, body: "{}"), Self.ok], budget: budget)
        var late = Self.quick
        late.deadline = budget.now + .seconds(1)
        await #expect(throws: ModelFailure.unavailable) { try await client.reply(to: late) }
        #expect(network.requests.count == 1)
        // The first request too is only given the time left, and none is sent once the deadline is past.
        #expect(try #require(network.requests.first).timeout <= 1)
        (client, network) = Self.client([Self.ok], budget: budget)
        late.deadline = budget.now - .seconds(1)
        await #expect(throws: ModelFailure.unavailable) { try await client.reply(to: late) }
        #expect(network.requests.isEmpty)
    }

    // MARK: Reading from Google and the forecast

    /// Three tries for a forecast that didn't come for a passing reason, one for a refusal, none past the budget.
    @Test func aForecastIsTriedAgainOnlyForTroubleThatPasses() async throws {
        let data = try PersonaFixture.data("open-meteo-recorded-dry.json")
        func fetch(_ failures: [any Error], budget: Duration = .seconds(30)) async -> (isRead: Bool, asked: Int) {
            let log = FetchLog()
            let client = ForecastClient(
                fetch: { url, _ in
                    await log.add(url)
                    let asked = await log.urls.count
                    if asked <= failures.count { throw failures[asked - 1] }
                    return data
                }, tries: ReadTries(pause: .milliseconds(1), budget: budget, jitter: { 1 }, clock: TestBudget().clock))
            let forecast = try? await client.forecast(at: TriggerRig.here, now: Clocks.morning)
            return (forecast != nil, await log.urls.count)
        }
        let busy = ForecastClient.Refused(status: 503)
        #expect(await fetch([busy, URLError(.timedOut)]) == (true, 3))
        #expect(await fetch([busy, busy, busy]) == (false, 3))
        #expect(await fetch([ForecastClient.Refused(status: 400)]) == (false, 1))
        #expect(await fetch([URLError(.cancelled)]) == (false, 1))
        #expect(await fetch([busy], budget: .zero) == (false, 0))
        #expect(ReadTries().pause < .seconds(1) && ReadTries().budget == .seconds(30))
    }

    /// The pages of one reading share one budget, and a background refresh's own end holds for every reading in it.
    @Test func oneBudgetHoldsForEveryPageAndForTheRefresh() async throws {
        func left(_ tries: ReadTries) async throws -> TimeInterval {
            try await tries.run(mayPass: { (_: any Error) in false }) { left in left }
        }
        let budget = TestBudget()
        let one = ReadTries(pause: .milliseconds(1), budget: .seconds(20), jitter: { 1 }, clock: budget.clock)
        let pages = one.sharingBudget()
        #expect(try await left(pages) == 20)
        budget.pass(.seconds(8))
        #expect(try await left(pages) == 12)
        let inRefresh = try await ReadTries.$refreshEnd.withValue(budget.now + .seconds(5)) { try await [left(one), left(pages)] }
        #expect(inRefresh == [5, 5])
        #expect(try await left(one) == 20)
    }

    @Test func retriesAndWebSearchesAreCountedApartFromAnswers() async throws {
        let usage = AIUsage(defaults: nil)
        _ = try await Self.client([.init(status: 503, body: "{}"), .init(status: 200, body: ShoeSearchTests.grounded)], usage: usage).0.reply(to: Self.quick)
        let day = await usage.day()
        #expect(day.calls == 1 && day.requests == 2 && day.searches == 1)
        // A day kept before these two were counted still reads.
        let old = try JSONDecoder().decode(AIUsage.Day.self, from: Data(#"{"day":"2026-12-01","calls":4,"input":10,"output":2,"thinking":0}"#.utf8))
        #expect(old.calls == 4 && old.requests == 0 && old.searches == 0)
    }

    @Test func whatIsLoggedAboutAnErrorNeverQuotesIt() {
        struct Shape: Decodable { var minutes: Int }
        do {
            _ = try JSONDecoder().decode(Shape.self, from: Data(#"{"minutes":"SECRET"}"#.utf8))
            Issue.record("it decoded")
        } catch {
            #expect(Logger.reason(error).contains("minutes") && !Logger.reason(error).contains("SECRET"))
        }
        do {
            _ = try JSONDecoder().decode([String: Shape].self, from: Data(#"{"My gym":{"minutes":"x"}}"#.utf8))
            Issue.record("it decoded")
        } catch {
            #expect(!Logger.reason(error, below: 1).contains("gym") && Logger.reason(error, below: 1).contains("minutes"))
        }
        let file = NSError(domain: NSCocoaErrorDomain, code: 260, userInfo: [NSFilePathErrorKey: "/private/SECRET.json", NSLocalizedDescriptionKey: "SECRET"])
        #expect(Logger.reason(file) == "NSCocoaErrorDomain 260")
        #expect(!Logger.reason(ModelFailure.invalid("SECRET words of the service")).contains("SECRET"))
    }
}
