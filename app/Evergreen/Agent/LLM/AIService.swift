import Foundation

/// The AI services Evergreen can think with. The person picks one in
/// Settings and brings their own key. Gemini has a client of its own; the rest
/// are reached through the chat-completions API they all offer, and "Custom"
/// is any other https address that speaks it.
enum AIService: String, CaseIterable, Identifiable, Sendable {
    case gemini, fal, openAI, claude, openRouter, deepSeek, grok, kimi, qwen, glm, miniMax, custom

    var id: String { rawValue }

    var name: String {
        switch self {
        case .gemini: "Gemini"
        case .fal: "FAL"
        case .openAI: "OpenAI"
        case .claude: "Claude"
        case .openRouter: "OpenRouter"
        case .deepSeek: "DeepSeek"
        case .grok: "Grok"
        case .kimi: "Kimi"
        case .qwen: "Qwen"
        case .glm: "GLM"
        case .miniMax: "MiniMax"
        case .custom: "Custom"
        }
    }

    /// Where requests go; empty for a custom service, whose address the person types.
    var address: String {
        switch self {
        case .gemini: "https://\(GeminiClient.host)/v1beta"
        case .fal: "https://fal.run/openrouter/router/openai/v1"
        case .openAI: "https://api.openai.com/v1"
        case .claude: "https://api.anthropic.com/v1"
        case .openRouter: "https://openrouter.ai/api/v1"
        case .deepSeek: "https://api.deepseek.com/v1"
        case .grok: "https://api.x.ai/v1"
        case .kimi: "https://api.moonshot.ai/v1"
        case .qwen: "https://dashscope-intl.aliyuncs.com/compatible-mode/v1"
        case .glm: "https://open.bigmodel.cn/api/paas/v4"
        case .miniMax: "https://api.minimax.io/v1"
        case .custom: ""
        }
    }

    /// Models to start from until the service's own list has loaded; the first is the one chosen for a new connection.
    var suggestedModels: [String] {
        switch self {
        case .gemini: [AIModels.standard]
        case .fal, .openRouter:
            ["google/gemini-4-hydrogen", "google/gemini-3.8-flash", "anthropic/claude-haiku-4.5", "openai/gpt-5-mini", "deepseek/deepseek-chat"]
        case .openAI: ["gpt-5-mini", "gpt-5", "gpt-5-nano"]
        case .claude: ["claude-haiku-5-5", "claude-sonnet-5-5", "claude-opus-5-5"]
        case .deepSeek: ["deepseek-chat", "deepseek-reasoner"]
        case .grok: ["grok-4-fast", "grok-4"]
        case .kimi: ["kimi-k2-turbo-preview"]
        case .qwen: ["qwen-flash", "qwen-plus", "qwen-max"]
        case .glm: ["glm-4.5-air", "glm-4.6"]
        case .miniMax: ["MiniMax-M2"]
        case .custom: []
        }
    }

    /// The page where the person makes a key; opened only when they tap its button, never called.
    var keyPage: URL? {
        switch self {
        case .gemini: URL(string: "https://aistudio.google.com/apikey")
        case .fal: URL(string: "https://fal.ai/dashboard/keys")
        case .openAI: URL(string: "https://platform.openai.com/api-keys")
        case .claude: URL(string: "https://console.anthropic.com/settings/keys")
        case .openRouter: URL(string: "https://openrouter.ai/settings/keys")
        case .deepSeek: URL(string: "https://platform.deepseek.com/api_keys")
        case .grok: URL(string: "https://console.x.ai")
        case .kimi: URL(string: "https://platform.moonshot.ai/console/api-keys")
        case .qwen: URL(string: "https://modelstudio.console.alibabacloud.com")
        case .glm: URL(string: "https://open.bigmodel.cn/usercenter/apikeys")
        case .miniMax: URL(string: "https://platform.minimax.io")
        case .custom: nil
        }
    }

    /// The button that opens that page: "Get a FAL key", "Get an OpenAI key".
    var getKeyWords: String { "AEIOU".contains(name.prefix(1)) ? String(localized: "Get an \(name) key") : String(localized: "Get a \(name) key") }

    /// Said when the service's list of models is kept by another one.
    var modelListNote: String? {
        self == .fal ? String(localized: "FAL’s list of models comes from openrouter.ai, asked for without your key.") : nil
    }

    /// FAL routes to OpenRouter's models, so both show that list. It is public: no key is sent for it.
    var listsModelsWithoutKey: Bool { self == .fal || self == .openRouter }

    /// Whether the service can search the web for an answer. Without it, shoe advice comes from the app's own rules.
    var searchesWeb: Bool { self == .gemini || listsModelsWithoutKey }
}

/// A service, its address and the model: everything about the connection but
/// the key. Two connections share a saved key only when they go to the same place.
struct AIConnection: Equatable, Sendable {
    var service = AIService.gemini
    /// The address typed for a custom service, as typed.
    var customAddress = ""
    var model = AIModels.standard

    static let standard = AIConnection()

    /// Where requests go: https only, with a host, and nothing in it but a path. Nil when the typed address isn't that.
    var base: URL? {
        guard service == .custom else { return URL(string: service.address) }
        var typed = customAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        while typed.hasSuffix("/") { typed.removeLast() }
        if typed.hasSuffix("/chat/completions") { typed.removeLast("/chat/completions".count) }
        guard let parts = URLComponents(string: typed), parts.scheme?.lowercased() == "https", let host = parts.host,
            host.wholeMatch(of: /[A-Za-z0-9.\-]+/) != nil, parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil
        else { return nil }
        return parts.url
    }

    /// What the service is called where the app says who gets what: a custom one by its host.
    var name: String { service == .custom ? base?.host() ?? String(localized: "your AI service") : service.name }

    /// The name a key is saved under: one for each service, and for a custom one, each host and port. So a key is never
    /// sent anywhere but the place it was given for. Gemini keeps the name it always had.
    func keyAccount(_ root: String) -> String {
        switch service {
        case .gemini: root
        case .custom: "\(root).custom.\(base?.host()?.lowercased() ?? ""):\(base?.port ?? Self.httpsPort)"
        default: "\(root).\(service.rawValue)"
        }
    }

    private static let httpsPort = 443

    /// Whether `model` can be a model's id here. Gemini's goes into the address, so it can't hold a slash or a colon.
    var modelIsValid: Bool {
        service == .gemini
            ? model.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9.\-]{2,63}/) != nil
            : model.wholeMatch(of: /[A-Za-z0-9][A-Za-z0-9._\-\/:@]{1,127}/) != nil
    }

    // MARK: Kept in the app's settings

    static let serviceKey = "ai_service"
    static let addressKey = "ai_address"

    /// The connection in use.
    static func load(from settings: UserDefaults) -> AIConnection {
        saved(settings.string(forKey: serviceKey).flatMap(AIService.init) ?? .gemini, in: settings)
    }

    /// What was last used with a service: its model, and a custom one's address.
    static func saved(_ service: AIService, in settings: UserDefaults) -> AIConnection {
        var connection = AIConnection(
            service: service, customAddress: service == .custom ? settings.string(forKey: addressKey) ?? "" : "",
            model: settings.string(forKey: modelKey(service))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
        if !connection.modelIsValid { connection.model = service.suggestedModels.first ?? "" }
        return connection
    }

    func save(to settings: UserDefaults) {
        settings.set(service.rawValue, forKey: Self.serviceKey)
        settings.set(model, forKey: Self.modelKey(service))
        if service == .custom { settings.set(customAddress, forKey: Self.addressKey) }
    }

    private static func modelKey(_ service: AIService) -> String {
        service == .gemini ? AIModels.settingKey : "\(AIModels.settingKey).\(service.rawValue)"
    }

    // MARK: Reaching it

    func client(key: String, session: URLSession, usage: AIUsage?, clock: BudgetClock = BudgetClock()) -> any LanguageModel {
        service == .gemini
            ? GeminiClient(key: key, session: session, usage: usage, clock: clock)
            : ChatClient(connection: self, key: key, session: session, usage: usage, clock: clock)
    }
}
