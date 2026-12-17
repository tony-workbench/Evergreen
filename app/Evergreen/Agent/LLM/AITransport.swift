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
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest) async -> URLRequest? { nil }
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
        guard HTTPStatus.success.contains(status) else { throw failure(status: status, message: answer.map(words) ?? "") }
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
            passing = (error as? URLError)?.code != .cancelled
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

/// A client that tries a request once more when it fails for a passing reason.
protocol RetryingClient: LanguageModel {
    /// How long to wait before the one retry of a step that runs behind the screen.
    var retryDelay: Duration { get }
    /// The same for a quick step the person is waiting on.
    var quickRetryDelay: Duration { get }
    /// How many times a step's time limit it gets. The limits are set for a fast model; a service where any model can be chosen gets more.
    var patience: Double { get }
    /// One try. `passing` is set when the failure may be gone a moment later.
    func send(_ request: ModelRequest, passing: inout Bool) async throws(ModelFailure) -> ModelReply
}

extension RetryingClient {
    /// A step with a time limit up to this is a quick one.
    static var quickLimit: TimeInterval { 10 }
    /// The longest a quick step keeps the person waiting, both tries and the pause together.
    static var quickBudget: TimeInterval { 12 }
    /// A second try of a quick step gets at least this long.
    static var shortestRetry: TimeInterval { 3 }

    /// One request, and one more try when no answer came for a passing reason: a timeout, no network, too many
    /// requests (429) or a server error. A refused key or a refused request is never tried again. A quick step's
    /// second try gets what is left of twelve seconds; a step behind the screen waits two seconds and tries with its own limit.
    /// All of these are longer by the client's `patience`.
    func reply(to request: ModelRequest) async throws(ModelFailure) -> ModelReply {
        let started = ContinuousClock().now
        let quick = request.timeout.map { $0 <= Self.quickLimit } ?? false
        var request = request
        request.timeout = request.timeout.map { $0 * patience }
        var passing = false
        do {
            return try await send(request, passing: &passing)
        } catch {
            guard passing, !Task.isCancelled else { throw error }
            var again = request
            if quick, let limit = request.timeout {
                try? await Task.sleep(for: quickRetryDelay)
                let spent = (ContinuousClock().now - started).components
                let left = Self.quickBudget * patience - Double(spent.seconds) - Double(spent.attoseconds) / 1e18
                again.timeout = min(limit, max(Self.shortestRetry, left))
            } else {
                try? await Task.sleep(for: retryDelay)
            }
            guard !Task.isCancelled else { throw error }
            var stillPassing = false
            do {
                return try await send(again, passing: &stillPassing)
            } catch let second {
                // The same trouble twice is reported as it first was; a different, lasting one (a refused key) as itself.
                throw stillPassing ? error : second
            }
        }
    }
}
