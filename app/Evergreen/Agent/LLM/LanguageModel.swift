import Foundation
import os

/// One request to a model: who it is, what was said so far, the tools it may
/// call and, for a structured answer, the JSON schema the answer must fit.
struct ModelRequest: Equatable, Sendable {
    /// A tool as the model sees it.
    struct Tool: Equatable, Sendable {
        var name: String
        var description: String
        var schema: JSONValue
    }

    var model: String
    var system: String
    /// The conversation in one neutral shape: `{"role": …, "content": …}`.
    var messages: [JSONValue]
    var tools: [Tool] = []
    /// Tools the service runs itself (web search), in Gemini's shape.
    var serverTools: [JSONValue] = []
    /// When set, the answer is JSON that fits this schema.
    var answerSchema: JSONValue? = nil
    /// The most tokens the answer may take; nil for the client's usual limit.
    var maxOutput: Int? = nil
    /// How long to wait for the answer, in seconds; nil for the client's usual limit. Quick steps give up sooner and let code carry on.
    var timeout: TimeInterval? = nil
    /// When whoever asks has to be done, for a step that is one of several: no try runs past it.
    var deadline: ContinuousClock.Instant? = nil
    /// How hard to think: low (no thinking, for sorting a sentence) or the model's default.
    var effort = "medium"
}

/// What came back.
struct ModelReply: Equatable, Sendable {
    /// A tool the model wants run.
    struct ToolCall: Equatable, Sendable {
        var id: String
        var name: String
        var input: JSONValue
    }

    /// Why it stopped: end_turn, tool_use, max_tokens, malformed or refusal.
    var stopReason: String
    /// The answer as blocks (text, tool_use), each keeping the API's own part
    /// under `part`. They go back unchanged in the next request of a tool loop.
    var content: [JSONValue]
    /// The pages a web search behind the answer came from: `{uri, title}` each.
    var sources: [JSONValue] = []

    var text: String {
        content.filter { $0["type"]?.string == "text" }.compactMap { $0["text"]?.string }.joined()
    }

    var toolCalls: [ToolCall] {
        content.filter { $0["type"]?.string == "tool_use" }.compactMap { block in
            guard let id = block["id"]?.string, let name = block["name"]?.string else { return nil }
            return ToolCall(id: id, name: name, input: block["input"] ?? .object([:]))
        }
    }
}

/// Why a request to the model failed. None of these carries the key.
enum ModelFailure: Error, Equatable {
    /// No key is connected.
    case noKey
    /// The key was refused (401 or 403).
    case keyRefused
    /// Too many requests, or the key's spending limit.
    case limited
    /// The service is busy or down, also after two more tries.
    case unavailable
    /// The request was refused as invalid; the API's own message.
    case invalid(String)
    /// Nothing is there: an unknown model, or a wrong address (404, or a redirect, which is never followed).
    case notFound
    /// No answer: offline or timed out.
    case unreachable
    /// An answer that couldn't be read.
    case unreadable
}

extension ModelFailure: CustomStringConvertible {
    /// The case alone: a service's own message may repeat what was sent, and failures are logged.
    var description: String {
        switch self {
        case .noKey: "noKey"
        case .keyRefused: "keyRefused"
        case .limited: "limited"
        case .unavailable: "unavailable"
        case .invalid: "invalid"
        case .notFound: "notFound"
        case .unreachable: "unreachable"
        case .unreadable: "unreadable"
        }
    }

    /// The same without the key, for when a service repeats it in its message: failures are logged.
    func hiding(_ key: String) -> ModelFailure {
        guard case .invalid(let message) = self, !key.isEmpty else { return self }
        return .invalid(message.replacing(key, with: "…"))
    }
}

/// Something that answers a `ModelRequest`: an AI service, or a script in tests.
protocol LanguageModel: Sendable {
    func reply(to request: ModelRequest) async throws(ModelFailure) -> ModelReply
}

extension LanguageModel {
    /// `reply(to:)` for callers that fall back when no answer comes: nil, with the failure in the log.
    func replyIfPossible(to request: ModelRequest) async -> ModelReply? {
        do {
            return try await reply(to: request)
        } catch {
            Logger.agent.notice("No answer from the model: \(error.description, privacy: .public)")
            return nil
        }
    }
}
