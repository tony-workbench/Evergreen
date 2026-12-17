import Foundation
import os

/// Talks to any service with a chat-completions API (FAL, OpenAI, Claude,
/// OpenRouter and the rest of `AIService`) with the person's own key. The key
/// goes in the `Authorization` header of requests to the connection's own
/// address and nowhere else.
///
/// Services differ in which options a model takes. When one refuses an option
/// by name, the request goes again without it, and that is remembered for the
/// model until the app closes. An answer's JSON schema is also written in the
/// instructions, so a model without structured output still gives the right shape.
struct ChatClient: RetryingClient {
    let connection: AIConnection
    let key: String
    var session: URLSession = AITransport.privateSession
    var usage: AIUsage? = nil
    var retryDelay: Duration = .seconds(2)
    var quickRetryDelay: Duration = .milliseconds(500)
    let patience = 2.5
    var jitter: @Sendable () -> Double = Retry.randomly
    var clock = BudgetClock()

    /// Room beside the answer for a model that thinks first: its thinking counts too.
    static let thinkingRoom = 4096

    /// The options a model may refuse.
    enum Option: CaseIterable, Sendable {
        case temperature, maxTokens, schema, effort

        /// How a refusal names it, without case, spaces, dashes or underscores. "Blocked by Google" is what a schema Google can't use comes back as.
        var names: [String] {
            switch self {
            case .temperature: ["temperature"]
            case .maxTokens: ["maxtokens", "maxcompletiontokens", "maxoutputtokens"]
            case .schema: ["responseformat", "jsonschema", "structuredoutput", "blockedby"]
            case .effort: ["reasoningeffort", "reasoning", "thinking"]
            }
        }

        static func named(in message: String) -> Set<Option> {
            let plain = message.lowercased().filter { $0.isLetter }
            return Set(allCases.filter { $0.names.contains(where: plain.contains) })
        }
    }

    /// The options each model has refused, by address and model.
    private static let refused = OSAllocatedUnfairLock<[String: Set<Option>]>(initialState: [:])

    // MARK: Request

    static func body(_ request: ModelRequest, service: AIService, without refused: Set<Option> = []) -> JSONValue {
        var system = request.system
        if let schema = request.answerSchema {
            system += "\n\nAnswer with one JSON object and nothing else. It must fit this JSON Schema:\n\(schema.text)"
        }
        var body: [String: JSONValue] = [
            "model": .string(request.model),
            "messages": .array((system.isEmpty ? [] : [["role": "system", "content": .string(system)]]) + messages(request.messages)),
        ]
        if !refused.contains(.temperature) { body["temperature"] = 0 }
        if !refused.contains(.maxTokens) {
            // OpenAI's newer models take only the newer name; the others know the older one.
            body[service == .openAI ? "max_completion_tokens" : "max_tokens"] = .number(Double((request.maxOutput ?? GeminiClient.maxOutput) + thinkingRoom))
        }
        if let schema = request.answerSchema, !refused.contains(.schema) {
            body["response_format"] = ["type": "json_schema", "json_schema": ["name": "answer", "strict": false, "schema": schema]]
        }
        if request.effort == "low", !refused.contains(.effort) { body["reasoning_effort"] = "low" }
        var tools: [JSONValue] = request.tools.map { tool in
            ["type": "function", "function": ["name": .string(tool.name), "description": .string(tool.description), "parameters": tool.schema]]
        }
        // The model searches by itself, with its own words, as often as it needs.
        if !request.serverTools.isEmpty { tools.append(["type": "openrouter:web_search"]) }
        if !tools.isEmpty { body["tools"] = .array(tools) }
        return .object(body)
    }

    /// The conversation in the API's shape: the model's own turns go back as they came, and each tool result is a message of its own.
    static func messages(_ messages: [JSONValue]) -> [JSONValue] {
        messages.flatMap { message -> [JSONValue] in
            guard let blocks = message["content"]?.array else { return [message] }
            if message["role"]?.string == "assistant" {
                if let own = blocks.lazy.compactMap({ $0["message"] }).first { return [own] }
                return [["role": "assistant", "content": .string(blocks.compactMap { $0["text"]?.string }.joined())]]
            }
            return blocks.map { block in
                guard block["type"]?.string == "tool_result" else { return ["role": "user", "content": block["text"] ?? ""] }
                let said = block["content"]?.string ?? block["content"]?.text ?? ""
                return [
                    "role": "tool", "tool_call_id": block["tool_use_id"] ?? "",
                    "content": .string(block["is_error"] == .bool(true) ? "Error: \(said)" : said),
                ]
            }
        }
    }

    // MARK: Sending

    func send(_ request: ModelRequest, passing: inout Bool) async throws(ModelFailure) -> ModelReply {
        guard !key.isEmpty else { throw .noKey }
        guard let base = connection.base else { throw .invalid("The address isn’t one I can use.") }
        guard request.serverTools.isEmpty || connection.service.searchesWeb else { throw .invalid("This service has no web search.") }
        let place = "\(base.absoluteString) \(request.model)"
        while true {
            let without = Self.refused.withLock { $0[place] ?? [] }
            var http = URLRequest(url: base.appending(path: "chat/completions"), timeoutInterval: request.timeout ?? GeminiClient.timeout * patience)
            http.httpMethod = "POST"
            http.setValue("application/json", forHTTPHeaderField: "Content-Type")
            Self.sign(&http, service: connection.service, key: key)
            let body = Self.body(request, service: connection.service, without: without)
            http.httpBody = Logger.agent.attempt("The request to the AI service couldn't be written") { try JSONEncoder().encode(body) }
            await usage?.countRequest()
            do {
                let answer = try await AITransport.answer(to: http, session: session, passing: &passing)
                // A failure inside an answer with status 200 may pass as well.
                if let code = Self.problem(in: answer)?["code"]?.number { passing = AITransport.mayPass(Int(code)) }
                let reply = try Self.reply(from: answer, wantsJSON: request.answerSchema != nil)
                await usage?.count(
                    AIUsage.Tokens(
                        input: Int(answer["usage"]?["prompt_tokens"]?.number ?? 0),
                        output: Int(answer["usage"]?["completion_tokens"]?.number ?? 0)),
                    searches: Self.searches(in: answer, sources: reply.sources))
                return reply
            } catch {
                // Each turn of the loop drops at least one more option, so it ends.
                guard case .invalid(let message) = error, !Task.isCancelled else { throw error.hiding(key) }
                let more = Option.named(in: message).subtracting(without)
                guard !more.isEmpty else { throw error.hiding(key) }
                Self.refused.withLock { $0[place, default: []].formUnion(more) }
            }
        }
    }

    /// How many web searches the service says it ran; when it doesn't say, an answer with pages behind it is one.
    private static func searches(in answer: JSONValue, sources: [JSONValue]) -> Int {
        answer["usage"]?["server_tool_use"]?["web_search_requests"]?.number.map { Int($0) } ?? (sources.isEmpty ? 0 : 1)
    }

    private static func sign(_ http: inout URLRequest, service: AIService, key: String) {
        http.setValue("\(service == .fal ? "Key" : "Bearer") \(key)", forHTTPHeaderField: "Authorization")
    }

    // MARK: Answer

    /// The answer in the app's own shape. The first block keeps the model's own message, which goes back with the next turn of a tool loop.
    static func reply(from answer: JSONValue, wantsJSON: Bool = false) throws(ModelFailure) -> ModelReply {
        if let problem = problem(in: answer) {
            throw AITransport.failure(status: Int(problem["code"]?.number ?? 0), message: problem["message"]?.string ?? "")
        }
        guard let choice = answer["choices"]?.array?.first, let message = choice["message"] else { throw .unreadable }
        let kept = (message.object ?? [:]).filter { ["role", "content", "tool_calls", "reasoning_details", "reasoning_content"].contains($0.key) }
        var content: [JSONValue] = [["type": "other", "message": .object(kept)]]
        var text = message["content"]?.string ?? (message["content"]?.array ?? []).compactMap { $0["text"]?.string }.joined()
        // Some models write their thinking in front of the answer.
        text = text.replacing(/^\s*<think>[\s\S]*?<\/think>\s*/, with: "")
        if wantsJSON { text = object(in: text) }
        // The pages found are in `sources`; some models also put links to them inside the sentences.
        let notes = message["annotations"]?.array ?? []
        if !notes.isEmpty { text = text.replacing(/[ \t]*\(?(?:\[[^\]\n]*\]\(https?:[^)\s]*\)[,;]?[ \t]*)+\)?/, with: "") }
        if !text.isEmpty { content.append(["type": "text", "text": .string(text)]) }
        var calls = 0
        var malformed = false
        for call in message["tool_calls"]?.array ?? [] {
            let given = call["function"]?["arguments"]?.string ?? ""
            let input = given.isEmpty ? JSONValue.object([:]) : JSONValue.parse(given)
            guard let id = call["id"]?.string, let name = call["function"]?["name"]?.string, let input, input.object != nil else {
                malformed = true
                continue
            }
            calls += 1
            content.append(["type": "tool_use", "id": .string(id), "name": .string(name), "input": input])
        }
        let stop: String =
            switch choice["finish_reason"]?.string {
            case _ where malformed: "malformed"
            case _ where message["refusal"]?.string?.isEmpty == false: "refusal"
            case "length": "max_tokens"
            case "content_filter": "refusal"
            default: calls > 0 ? "tool_use" : "end_turn"
            }
        let sources = notes.compactMap { note -> JSONValue? in
            guard let url = note["url_citation"]?["url"] else { return nil }
            return ["uri": url, "title": note["url_citation"]?["title"] ?? .null]
        }
        return ModelReply(stopReason: stop, content: content, sources: sources)
    }

    /// What went wrong, when a service says so in an answer with status 200.
    private static func problem(in answer: JSONValue) -> JSONValue? {
        let problem = answer["choices"]?.array?.first?["error"] ?? (answer["choices"] == nil ? answer["error"] : nil)
        return problem == .null ? nil : problem
    }

    /// The JSON object in an answer that has a code fence or a sentence around it; the text itself when there is none.
    static func object(in text: String) -> String {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end else { return text }
        return String(text[start...end])
    }

    // MARK: The service's models

    /// The ids of the models that answer in words. FAL and OpenRouter share one public list, asked for without the key.
    static func models(_ connection: AIConnection, key: String, session: URLSession) async throws(ModelFailure) -> [String] {
        let service = connection.service
        let base = service.listsModelsWithoutKey ? URL(string: AIService.openRouter.address) : connection.base
        guard let base else { throw .invalid("The address isn’t one I can use.") }
        var http = URLRequest(url: base.appending(path: "models"), timeoutInterval: AITransport.listTimeout)
        if !service.listsModelsWithoutKey {
            guard !key.isEmpty else { throw .noKey }
            if service == .claude {
                http.setValue(key, forHTTPHeaderField: "x-api-key")
                http.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            } else {
                sign(&http, service: service, key: key)
            }
        }
        do { return ids(in: try await AITransport.answer(to: http, session: session)) } catch { throw error.hiding(key) }
    }

    /// Names of models that don't answer in words.
    private static let otherKinds = ["embed", "tts", "whisper", "dall-e", "image", "moderation", "audio", "transcribe", "imagen", "veo", ":batch"]

    static func ids(in answer: JSONValue) -> [String] {
        (answer["data"]?.array ?? []).compactMap { model -> String? in
            guard let id = model["id"]?.string, !otherKinds.contains(where: id.lowercased().contains),
                model["architecture"]?["output_modalities"]?.array?.contains("text") ?? true,
                AIConnection(service: .custom, model: id).modelIsValid
            else { return nil }
            return id
        }.sorted()
    }
}
