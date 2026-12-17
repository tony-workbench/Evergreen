import Foundation
import os

/// How every AI service is reached: a session that keeps nothing, the answer
/// or the failure in the app's own words, and no following a redirect, so a
/// request with the key in it goes to the address it was made for or nowhere.
enum AITransport {
    /// No cache on disk, no cookies, no stored credentials.
    static let privateSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.httpCookieStorage = nil
        return URLSession(configuration: configuration)
    }()
    /// How long checking a connection or listing models may take.
    static let listTimeout: TimeInterval = 30

    /// Refuses every redirect: its answer comes back as a failure instead.
    final class StaysPut: NSObject, URLSessionTaskDelegate, Sendable {
        func urlSession(
            _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest
        ) async -> URLRequest? { nil }
    }

    /// Sends a request and reads the answer or the failure. For a call that isn't tried again (a list of models).
    static func answer(to http: URLRequest, session: URLSession) async throws(ModelFailure) -> JSONValue {
        var passing = false
        return try await answer(to: http, session: session, passing: &passing)
    }

    /// The same; `passing` is set when the failure is one that may be gone a moment later.
    static func answer(to http: URLRequest, session: URLSession, passing: inout Bool) async throws(ModelFailure) -> JSONValue {
        let (data, status) = try await fetch(http, session: session, passing: &passing)
        passing = mayPass(status)
        let answer = Logger.agent.attempt("The AI service's answer (status \(status)) couldn't be read") {
            try JSONDecoder().decode(JSONValue.self, from: data)
        }
        guard HTTPStatus.success.contains(status) else {
            let refused = failure(status: status, message: answer.map(words) ?? "")
            Logger.agent.notice("The AI service answered with status \(status): \(refused.description, privacy: .public)")
            throw refused
        }
        guard let answer else { throw .unreadable }
        return answer
    }

    /// What a refusal says, wherever the service puts it.
    private static func words(_ answer: JSONValue) -> String {
        answer["error"]?["message"]?.string ?? answer["error"]?.string ?? answer["detail"]?.string ?? answer["message"]?.string ?? ""
    }

    /// Statuses that may be gone a moment later: a timeout, too many requests, a closed connection; and every server error.
    private static let passingStatuses: Set<Int> = [HTTPStatus.requestTimeout, HTTPStatus.tooManyRequests, HTTPStatus.clientClosed]
    private static let firstServerError = 500

    /// Whether a failure with this status may be gone a moment later.
    static func mayPass(_ status: Int) -> Bool { passingStatuses.contains(status) || status >= firstServerError }

    /// The HTTP statuses a service's answers are told apart by.
    private enum HTTPStatus {
        static let success = 200..<300
        static let badRequest = 400
        static let unauthorized = 401
        static let paymentRequired = 402
        static let forbidden = 403
        static let moved = 300..<400
        static let notFound = 404
        static let requestTimeout = 408
        static let tooManyRequests = 429
        /// A connection closed before the answer.
        static let clientClosed = 499
    }

    /// The answer's bytes and HTTP status. No answer at all (a timeout, no network) is `.unreachable`.
    private static func fetch(_ http: URLRequest, session: URLSession, passing: inout Bool) async throws(ModelFailure) -> (Data, Int) {
        do {
            let (data, response) = try await session.data(for: http, delegate: StaysPut())
            return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            // A cancelled request is the person's own doing, so it isn't tried again.
            let code = (error as? URLError)?.code
            passing = code != .cancelled
            Logger.agent.notice("No answer from the AI service (network error \(code?.rawValue ?? 0))")
            throw .unreachable
        }
    }

    /// A status outside 2xx as the app names it.
    static func failure(status: Int, message: String) -> ModelFailure {
        switch status {
        // "Blocked by Google": the company behind the model turned the request down, not the key.
        case HTTPStatus.forbidden where message.localizedCaseInsensitiveContains("blocked"): .invalid(message)
        case HTTPStatus.unauthorized, HTTPStatus.forbidden: .keyRefused
        // A key the API doesn't know comes back as an invalid request.
        case HTTPStatus.badRequest where message.localizedCaseInsensitiveContains("API key"): .keyRefused
        case HTTPStatus.paymentRequired, HTTPStatus.tooManyRequests: .limited
        case HTTPStatus.notFound, HTTPStatus.moved: .notFound
        case HTTPStatus.requestTimeout, HTTPStatus.clientClosed, firstServerError...: .unavailable
        default: .invalid(message.isEmpty ? "The request was refused (\(status))." : message)
        }
    }
}

/// A client that tries a request again when it fails for a passing reason.
protocol RetryingClient: LanguageModel {
    /// How long to wait before the second try of a step that runs behind the screen; the third waits longer.
    var retryDelay: Duration { get }
    /// The same for a quick step the person is waiting on.
    var quickRetryDelay: Duration { get }
    /// How many times a step's time limit it gets. The limits are set for a fast model; a service where any model can be chosen gets more.
    var patience: Double { get }
    /// What each wait is multiplied by, so many phones don't all come back at the same moment.
    var jitter: @Sendable () -> Double { get }
    /// What the budget is measured with, and the waits are waited with.
    var clock: BudgetClock { get }
    /// One try. `passing` is set when the failure may be gone a moment later.
    func send(_ request: ModelRequest, passing: inout Bool) async throws(ModelFailure) -> ModelReply
}

/// The numbers behind the tries of a `RetryingClient`.
enum Retry {
    /// The first try and two more.
    static let tries = 3
    /// Each wait is this many times the one before it: 2 seconds, then 5.
    static let growth = 2.5
    /// How far a wait may be off its length, either way.
    static let spread = 0.8...1.2

    static let randomly: @Sendable () -> Double = { .random(in: spread) }
}

/// The clock a budget is kept with: time that goes on while the phone sleeps. A test gives one it moves itself, so that
/// what it checks doesn't depend on how busy the machine is.
struct BudgetClock: Sendable {
    var now: @Sendable () -> ContinuousClock.Instant = { ContinuousClock().now }
    var sleep: @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
}

extension RetryingClient {
    /// A step with a time limit up to this is a quick one.
    static var quickLimit: TimeInterval { 10 }
    /// The longest a quick step keeps the person waiting, all tries and pauses together.
    static var quickBudget: TimeInterval { 12 }
    /// The same for a step behind the screen.
    static var longBudget: TimeInterval { 120 }
    /// With less time left than this, no further try is made: no model answers that fast.
    static var shortestRetry: TimeInterval { 3 }

    /// One request, and up to two more tries when no answer came for a passing reason: a timeout, no network, too many
    /// requests (429) or a server error. A refused key or a refused request is never tried again. Each try has the step's
    /// own time limit, cut to what is left of one budget for all of them, and of the request's own deadline when it has one.
    /// The limits and the budget are longer by the client's `patience`.
    func reply(to request: ModelRequest) async throws(ModelFailure) -> ModelReply {
        let quick = request.timeout.map { $0 <= Self.quickLimit } ?? false
        let limit = (request.timeout ?? GeminiClient.timeout) * patience
        var end = clock.now() + .seconds((quick ? Self.quickBudget : Self.longBudget) * patience)
        if let deadline = request.deadline { end = min(end, deadline) }
        var pause = quick ? quickRetryDelay : retryDelay
        var first: ModelFailure?
        for attempt in 1...Retry.tries {
            var request = request
            let left = clock.now().duration(to: end).inSeconds
            // Nothing is sent once the time is up, the first request included.
            guard left > 0 else { throw first ?? .unavailable }
            request.timeout = min(limit, left)
            var passing = false
            do {
                return try await send(request, passing: &passing)
            } catch {
                // The same trouble again is reported as it first was; a different, lasting one (a refused key) as itself.
                guard passing else { throw error }
                let reported = first ?? error
                first = reported
                let wait = pause * jitter()
                guard attempt < Retry.tries, !Task.isCancelled,
                    (clock.now() + wait).duration(to: end).inSeconds >= Self.shortestRetry
                else { throw reported }
                try? await clock.sleep(wait)
                guard !Task.isCancelled else { throw reported }
                pause = pause * Retry.growth
            }
        }
        throw first ?? .unreachable
    }
}

extension Duration {
    var inSeconds: TimeInterval { self / .seconds(1) }
}
