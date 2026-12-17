import Foundation
import Testing

@testable import Evergreen

/// Every service but Gemini, through the chat-completions API: where a request
/// goes and with which key, what happens when a model refuses an option, how an
/// answer is read, and that a key saved for one service never reaches another.
/// A scripted network; nothing is sent.
struct ChatClientTests {
    static let key = "test-only-key-000-not-real-7c1d"
    static let ok = ScriptedNetwork.Answer(
        status: 200,
        body: #"{"choices":[{"message":{"role":"assistant","content":"OK"},"finish_reason":"stop"}],"usage":{"prompt_tokens":9,"completion_tokens":2}}"#)
    static let list = ScriptedNetwork.Answer(
        status: 200,
        body:
            #"{"data":[{"id":"openai/gpt-5-mini"},{"id":"google/gemini-4-hydrogen","architecture":{"output_modalities":["text"]}},{"id":"google/veo-4"},{"id":"x/painter","architecture":{"output_modalities":["image"]}},{"id":"google/gemini-4-hydrogen:batch"}]}"#
    )

    static func client(
        _ service: AIService = .fal, model: String = "m-\(UUID().uuidString)", address: String = "",
        answers: [ScriptedNetwork.Answer]
    ) -> (ChatClient, ScriptedNetwork.Script) {
        let network = ScriptedNetwork.session(answers)
        var client = ChatClient(connection: AIConnection(service: service, customAddress: address, model: model), key: key, session: network.session)
        client.retryDelay = .milliseconds(1)
        client.quickRetryDelay = .milliseconds(1)
        client.clock = TestBudget().clock
        return (client, network.script)
    }

    static func request(_ model: String, schema: JSONValue? = nil, web: Bool = false) -> ModelRequest {
        ModelRequest(
            model: model, system: "Be brief.", messages: [["role": "user", "content": "Hi"]], serverTools: web ? [ShoeSearch.tool] : [],
            answerSchema: schema, effort: "low")
    }

    @Test(arguments: [
        (AIService.fal, "https://fal.run/openrouter/router/openai/v1/chat/completions", "Key "),
        (.openAI, "https://api.openai.com/v1/chat/completions", "Bearer "),
        (.claude, "https://api.anthropic.com/v1/chat/completions", "Bearer "),
    ])
    func theRequestGoesToTheChosenServiceWithTheKeyInItsHeaderOnly(service: AIService, address: String, scheme: String) async throws {
        var (client, network) = Self.client(service, answers: [Self.ok])
        let usage = AIUsage(defaults: nil)
        client.usage = usage
        let reply = try await client.reply(to: Self.request(client.connection.model))
        #expect(reply.text == "OK" && reply.stopReason == "end_turn")
        let sent = try #require(network.requests.first)
        #expect(network.requests.count == 1 && sent.url == address)
        #expect(sent.headers["Authorization"] == scheme + Self.key)
        #expect(!sent.body.contains(Self.key) && sent.headers.filter { $0.value.contains(Self.key) }.count == 1)
        let day = await usage.day()
        #expect(day.calls == 1 && day.input == 9 && day.output == 2 && day.requests == 1 && day.searches == 0)
    }

    @Test func aCustomAddressIsHttpsWithNothingButAPath() {
        func base(_ typed: String) -> String? { AIConnection(service: .custom, customAddress: typed, model: "m").base?.absoluteString }
        #expect(base(" https://llm.example.com:8443/v1/ ") == "https://llm.example.com:8443/v1")
        #expect(base("https://llm.example.com/v1/chat/completions") == "https://llm.example.com/v1")
        for wrong in [
            "", "llm.example.com", "http://llm.example.com/v1", "https://", "https://a:b@llm.example.com", "https://llm.example.com/v1?key=1", "file:///etc",
        ] {
            #expect(base(wrong) == nil, "\(wrong)")
        }
    }

    @Test func eachServiceAndEachCustomHostHasItsOwnKey() {
        let custom = ["https://a.example.com/v1", "https://b.example.com/v1", "https://a.example.com:8443/v1"].map {
            AIConnection(service: .custom, customAddress: $0, model: "m")
        }
        let accounts = (AIService.allCases.filter { $0 != .custom }.map { AIConnection(service: $0) } + custom).map { $0.keyAccount("root") }
        #expect(Set(accounts).count == accounts.count && accounts.first == "root")
        // Another path or model at the same host is the same place.
        #expect(AIConnection(service: .custom, customAddress: "https://A.example.com/v2", model: "n").keyAccount("root") == custom[0].keyAccount("root"))
    }

    @Test func anOptionAModelRefusesIsLeftOutAndRemembered() async throws {
        let (client, network) = Self.client(answers: [
            .error(400, "Unsupported parameter: 'temperature' is not supported with this model."),
            .error(400, "This response_format type is unavailable now"), Self.ok, Self.ok,
        ])
        let request = Self.request(client.connection.model, schema: Router.schema)
        #expect(try await client.reply(to: request).stopReason == "end_turn")
        _ = try await client.reply(to: request)
        let bodies = network.requests.map { JSONValue.parse($0.body) ?? .null }
        #expect(bodies.count == 4)
        #expect(bodies[safe: 0]?["temperature"] == 0 && bodies[safe: 0]?["response_format"] != nil && bodies[safe: 0]?["reasoning_effort"] == "low")
        #expect(bodies[safe: 1]?["temperature"] == nil && bodies[safe: 1]?["response_format"] != nil)
        #expect(bodies[safe: 2]?["response_format"] == nil && bodies[safe: 2] == bodies[safe: 3])
        // The schema is in the instructions whatever the model takes.
        #expect(bodies[safe: 3]?["messages"]?.array?.first?["content"]?.string?.contains(Router.schema.text) == true)
        // "Blocked by Google" isn't about the key: the same question goes again with the schema only in the instructions.
        let (blocked, tries) = Self.client(answers: [.error(403, "Blocked by Google"), Self.ok])
        #expect(await blocked.replyIfPossible(to: Self.request(blocked.connection.model, schema: Router.schema))?.text == "OK" && tries.requests.count == 2)
        // A refusal that names no option is final.
        let (other, seen) = Self.client(answers: [.error(400, "nope is not a valid model ID"), Self.ok])
        await #expect(throws: ModelFailure.invalid("nope is not a valid model ID")) { try await other.reply(to: Self.request(other.connection.model)) }
        #expect(seen.requests.count == 1)
    }

    @Test func failuresAreToldApartWhateverShapeTheyComeIn() async {
        for (answer, expected) in [
            (ScriptedNetwork.Answer(status: 401, body: #"{"detail":"invalid key credentials"}"#), ModelFailure.keyRefused),
            (.init(status: 402, body: "{}"), .limited),
            (.init(status: 404, body: "{}"), .notFound),
            (.init(status: 200, body: #"{"error":{"code":402,"message":"Out of credit"}}"#), .limited),
            (.init(status: 200, body: "<html>"), .unreadable), (.init(status: 200, body: "{}"), .unreadable),
        ] {
            let (client, _) = Self.client(answers: [answer])
            await #expect(throws: expected) { try await client.reply(to: Self.request(client.connection.model)) }
        }
        // A passing failure is tried once more, also when it comes inside an answer with status 200.
        for blip in [ScriptedNetwork.Answer(status: 503, body: "{}"), .init(status: 200, body: #"{"error":{"code":503,"message":"Busy"}}"#)] {
            let (busy, network) = Self.client(answers: [blip, Self.ok])
            #expect(await busy.replyIfPossible(to: Self.request(busy.connection.model))?.text == "OK" && network.requests.count == 2)
        }
    }

    @Test func aRedirectIsNeverFollowedAndAKeySaidBackIsHidden() async {
        let (moved, network) = Self.client(answers: [.init(status: 302, body: "https://elsewhere.example.com/chat/completions"), Self.ok])
        await #expect(throws: ModelFailure.notFound) { try await moved.reply(to: Self.request(moved.connection.model)) }
        #expect(network.requests.count == 1 && !network.requests.contains { $0.url.contains("elsewhere") })
        let (echo, _) = Self.client(answers: [.error(422, "Bad value \(Self.key)")])
        await #expect(throws: ModelFailure.invalid("Bad value …")) { try await echo.reply(to: Self.request(echo.connection.model)) }
    }

    @Test func aSlowerModelGetsLongerThanTheLimitSetForAFastOne() async {
        let (client, network) = Self.client(answers: [.init(status: 503, body: "{}"), Self.ok])
        var request = Self.request(client.connection.model)
        request.timeout = Router.quick
        _ = await client.replyIfPossible(to: request)
        let limits = network.requests.map(\.timeout)
        #expect(limits.count == 2 && limits[safe: 0] == Router.quick * client.patience, "\(limits)")
        #expect((limits[safe: 1] ?? 0) >= ChatClient.shortestRetry && client.patience > 2, "\(limits)")
    }

    @Test func aCutOffAnswerGetsMoreRoomWhenAskedAgain() {
        var request = Self.request("m")
        request.maxOutput = 2000
        let first = ChatClient.body(request, service: .fal)["max_tokens"]?.number ?? 0
        request.maxOutput = 4000
        #expect(first > 2000 && (ChatClient.body(request, service: .fal)["max_tokens"]?.number ?? 0) == first + 2000)
    }

    @Test func aToolCallAndItsResultGoBackInTheServicesOwnShape() throws {
        let answer = try #require(
            JSONValue.parse(
                #"{"choices":[{"message":{"role":"assistant","content":null,"refusal":null,"tool_calls":[{"type":"function","index":0,"id":"c1","function":{"name":"stop_memory","arguments":"{\"key\":\"k1\"}"}}],"reasoning_details":[{"type":"reasoning.encrypted","data":"sig"}]},"finish_reason":"tool_calls"}]}"#
            ))
        let reply = try ChatClient.reply(from: answer)
        #expect(reply.stopReason == "tool_use" && reply.toolCalls == [.init(id: "c1", name: "stop_memory", input: ["key": "k1"])])
        let sent = ChatClient.messages([
            ["role": "user", "content": "Stop"], ["role": "assistant", "content": .array(reply.content)],
            ["role": "user", "content": [["type": "tool_result", "tool_use_id": "c1", "content": "No.", "is_error": true]]],
        ])
        #expect(sent.count == 3 && sent[safe: 0] == ["role": "user", "content": "Stop"])
        #expect(sent[safe: 1]?["tool_calls"] == answer["choices"]?.array?.first?["message"]?["tool_calls"])
        #expect(sent[safe: 1]?["reasoning_details"] != nil && sent[safe: 1]?["refusal"] == nil)
        #expect(sent[safe: 2] == ["role": "tool", "tool_call_id": "c1", "content": "Error: No."])
        // Arguments that aren't JSON are not run.
        let broken = try #require(JSONValue.parse(#"{"choices":[{"message":{"tool_calls":[{"id":"c","function":{"name":"x","arguments":"{oops"}}]}}]}"#))
        #expect(try ChatClient.reply(from: broken).stopReason == "malformed")
    }

    @Test func anAnswerIsReadWithoutThinkingFencesOrSmallTalk() throws {
        func read(_ text: String, json: Bool = true, finish: String = "stop") throws -> ModelReply {
            try ChatClient.reply(from: ["choices": [["message": ["content": .string(text)], "finish_reason": .string(finish)]]], wantsJSON: json)
        }
        #expect(try read("<think>a {b}</think>\n```json\n{\"agent\":\"plan\"}\n```").text == #"{"agent":"plan"}"#)
        #expect(try read("Sure: hello", json: false).text == "Sure: hello" && read("no json").text == "no json")
        #expect(try read("{", finish: "length").stopReason == "max_tokens" && read("", finish: "content_filter").stopReason == "refusal")
    }

    @Test func theWebIsSearchedOnlyWhereTheServiceCan() async throws {
        let found = ScriptedNetwork.Answer(
            status: 200,
            body:
                #"{"choices":[{"message":{"content":"Ghost 17: soft and steady ([shoes.example.com](https://shoes.example.com/a), [b](https://b.example.com)).\nRide 18: firmer. [a](https://a.example.com)","annotations":[{"type":"url_citation","url_citation":{"url":"https://shoes.example.com/a","title":"Best shoes"}}]},"finish_reason":"stop"}]}"#
        )
        let (client, network) = Self.client(answers: [found])
        let reply = try await client.reply(to: Self.request(client.connection.model, web: true))
        #expect(reply.text == "Ghost 17: soft and steady.\nRide 18: firmer.")
        #expect(reply.sources == [["uri": "https://shoes.example.com/a", "title": "Best shoes"]])
        #expect(JSONValue.parse(network.requests.first?.body ?? "")?["tools"] == [["type": "openrouter:web_search"]])
        let (none, silent) = Self.client(.deepSeek, answers: [found])
        #expect(await none.replyIfPossible(to: Self.request(none.connection.model, web: true)) == nil && silent.requests.isEmpty)
    }

    // MARK: Connecting

    @MainActor @Test func connectingFALChecksKeyAndModelThenSwitchesAndNoKeyTravels() async throws {
        let (model, root) = try GeminiClientTests.unconnected()
        let fal = AIConnection(service: .fal, model: "google/gemini-4-hydrogen")
        let openAI = AIConnection(service: .openAI, model: "gpt-5-mini")
        defer { for one in [fal, openAI, .standard] { model.removeKey(for: one) } }
        #expect(root.save("gemini-own-key-1111"))
        model.aiKeyTail = "…1111"

        // A wrong model: nothing is saved and the old connection stays.
        var network = ScriptedNetwork.session([.error(400, "nope (\(Self.key))")])
        model.aiSession = network.session
        let problem = try #require(await model.connectAI(key: Self.key, to: fal))
        #expect(problem == "FAL couldn’t use the model “google/gemini-4-hydrogen”. Choose another one.")
        #expect(model.aiConnection == .standard && model.keyTail(for: fal) == nil && model.aiKeyTail == "…1111")

        // A working one: one tiny question with the key, then the public list without it.
        network = ScriptedNetwork.session([Self.ok, Self.list])
        model.aiSession = network.session
        #expect(await model.connectAI(key: " \(Self.key) ", to: fal) == nil)
        #expect(model.aiConnection == fal && model.aiKeyTail == "…7c1d" && AIConnection.load(from: model.settings) == fal)
        #expect(model.aiModels == ["google/gemini-4-hydrogen", "openai/gpt-5-mini"])
        #expect(network.script.requests.map(\.url) == ["https://fal.run/openrouter/router/openai/v1/chat/completions", "https://openrouter.ai/api/v1/models"])
        #expect(network.script.requests[safe: 1]?.headers.values.allSatisfy { !$0.contains(Self.key) } == true)
        #expect((model.languageModel as? ChatClient)?.connection == fal && model.currentKey == Self.key)

        // Another service has no key of its own, so nothing is asked of it; the two saved keys are still where they were.
        network = ScriptedNetwork.session([Self.ok])
        model.aiSession = network.session
        #expect(await model.connectAI(key: "", to: openAI) == "Paste your key first.")
        _ = await model.models(for: openAI, typedKey: "")
        #expect(network.script.requests.isEmpty && root.load() == "gemini-own-key-1111")

        // Removing FAL's key leaves Gemini's, which connects again without typing it.
        model.removeKey(for: fal)
        #expect(!model.aiConnected && model.languageModel == nil)
        model.aiSession = ScriptedNetwork.session([.init(status: 200, body: GeminiClientTests.models)]).session
        #expect(await model.connectAI(key: "", to: .standard) == nil)
        #expect(model.aiConnection == .standard && model.aiKeyTail == "…1111" && model.languageModel is GeminiClient)
    }

    @MainActor @Test func removingAKeyStopsACheckStillRunningForIt() async throws {
        let (model, _) = try GeminiClientTests.unconnected()
        let fal = AIConnection(service: .fal, model: "google/gemini-4-hydrogen")
        defer { model.removeKey(for: fal) }
        // Removed while the last answer is on its way.
        let network = ScriptedNetwork.session([Self.ok, Self.list])
        model.aiSession = network.session
        let check = Task { await model.connectAI(key: Self.key, to: fal) }
        while network.script.requests.isEmpty { await Task.yield() }
        model.removeKey(for: fal)
        #expect(await check.value == "Check cancelled." && model.aiConnection == .standard && model.keyTail(for: fal) == nil)
    }

    @Test func everyServiceStartsWithAModelItCanUse() throws {
        let settings = try #require(UserDefaults(suiteName: "services-\(UUID().uuidString)"))
        for service in AIService.allCases where service != .custom {
            let start = AIConnection.saved(service, in: settings)
            #expect(start.modelIsValid && start.base?.scheme == "https" && service.keyPage?.scheme == "https", "\(service)")
        }
        #expect(!AIConnection.saved(.custom, in: settings).modelIsValid)
        // Each service keeps its own choice of model.
        AIConnection(service: .fal, model: "openai/gpt-5-mini").save(to: settings)
        AIConnection(service: .custom, customAddress: "https://llm.example.com/v1", model: "mine").save(to: settings)
        #expect(AIConnection.load(from: settings).name == "llm.example.com" && AIConnection.saved(.fal, in: settings).model == "openai/gpt-5-mini")
    }
}
