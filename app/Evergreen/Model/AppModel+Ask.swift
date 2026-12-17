import Foundation

/// Words for what went wrong with the AI, and the short list of what happened for Settings.
extension AppModel {
    /// Why a key couldn't be connected, at a service other than Gemini too. The service's own words are never shown: they may repeat the key.
    nonisolated static func keyProblem(_ failure: ModelFailure, with connection: AIConnection = .standard) -> String {
        if connection.service == .gemini, failure != .notFound { return geminiKeyProblem(failure) }
        let name = connection.name
        return switch failure {
        case .keyRefused, .noKey: String(localized: "\(name) didn’t accept that key. Check that you copied all of it.")
        case .limited: String(localized: "That key has hit its limit, or its credit has run out. Check it at \(name), then try again.")
        case .invalid: String(localized: "\(name) couldn’t use the model “\(connection.model)”. Choose another one.")
        case .unreachable: String(localized: "I couldn’t reach \(name). Check your connection and try again.")
        case .notFound where connection.service == .custom:
            String(localized: "There is nothing for me at that address, or no model “\(connection.model)” there. Check both.")
        case .notFound: String(localized: "\(name) has no model “\(connection.model)”. Choose another one.")
        case .unreadable where connection.service == .custom: String(localized: "\(name) answered in a way I can’t read. Check the address.")
        case .unreadable: String(localized: "\(name) answered in a way I can’t read. Try again, or choose another model.")
        case .unavailable: String(localized: "\(name) is busy just now. Try again in a moment.")
        }
    }

    private nonisolated static func geminiKeyProblem(_ failure: ModelFailure) -> String {
        switch failure {
        case .keyRefused, .noKey:
            String(localized: "Google didn’t accept that key. Check that you copied all of it.")
        case .limited:
            String(localized: "That key has hit its limit, or its credit has run out. Check it in Google AI Studio, then try again.")
        case .invalid(let message) where message.lowercased().contains("billing") || message.lowercased().contains("free tier"):
            String(localized: "That key needs billing turned on in Google AI Studio.")
        case .unreachable:
            String(localized: "I couldn’t reach Google. Check your connection and try again.")
        case .unavailable, .invalid, .unreadable, .notFound:
            String(localized: "Google couldn’t check the key just now. Try again in a moment.")
        }
    }

    /// The list of what the app did keeps this many lines, newest first.
    static let activityLines = 5

    /// Adds a line to what the app did lately, read by the tests and never shown: "07:02 Memory updated".
    func log(_ line: String) {
        activity = Array((["\(now.formatted(date: .omitted, time: .shortened)) \(line)"] + activity).prefix(Self.activityLines))
    }

    /// A failure in words for the person. Never anything about the key itself.
    nonisolated static func plain(_ failure: ModelFailure) -> String {
        switch failure {
        case .noKey: String(localized: "Connect your AI key first.")
        case .keyRefused: String(localized: "Your AI key was refused. Check it in Settings.")
        case .limited: String(localized: "Your AI key has hit its limit for now. Try again in a little while.")
        case .unavailable, .unreachable: String(localized: "I couldn’t reach your AI just now. Try again in a moment.")
        case .notFound: String(localized: "Your AI service doesn’t have the model you chose. Choose another in Settings.")
        case .invalid, .unreadable: String(localized: "Something went wrong with that request. Try saying it another way.")
        }
    }
}

/// Ask Evergreen and the AI key as the views and the other parts of the app model reach them (AskEvergreen.swift).
extension AppModel {
    var aiKeyTail: String? {
        get { asking.aiKeyTail }
        set { asking.aiKeyTail = newValue }
    }

    var sessionKey: String? {
        get { asking.sessionKey }
        set { asking.sessionKey = newValue }
    }

    /// The AI service in use, and its model.
    var aiConnection: AIConnection {
        get { asking.connection }
        set { asking.connection = newValue }
    }

    var aiModels: [String] {
        get { asking.aiModels }
        set { asking.aiModels = newValue }
    }

    var scriptedModel: (any LanguageModel)? {
        get { asking.scriptedModel }
        set { asking.scriptedModel = newValue }
    }

    var aiSession: URLSession {
        get { asking.aiSession }
        set { asking.aiSession = newValue }
    }

    var ask: AskState {
        get { asking.ask }
        set { asking.ask = newValue }
    }

    var askTask: Task<Void, Never>? {
        get { asking.askTask }
        set { asking.askTask = newValue }
    }

    /// The sentence of the question that just failed, for the field to offer again.
    var unanswered: AskEvergreen.Unanswered? { asking.unanswered }

    var pendingMemory: PendingMemory? {
        get { asking.pendingMemory }
        set { asking.pendingMemory = newValue }
    }

    var memorySheetAsked: Bool {
        get { asking.memorySheetAsked }
        set { asking.memorySheetAsked = newValue }
    }

    var askWithoutModel: Bool {
        get { asking.askWithoutModel }
        set { asking.askWithoutModel = newValue }
    }

    var aiConnected: Bool { asking.aiConnected }

    func connectAI(key: String, to chosen: AIConnection? = nil) async -> String? { await asking.connectAI(key: key, to: chosen) }

    func removeKey(for chosen: AIConnection) { asking.removeKey(for: chosen) }

    func keyTail(for chosen: AIConnection) -> String? { asking.keyTail(for: chosen) }

    func models(for chosen: AIConnection, typedKey: String) async -> [String]? { await asking.models(for: chosen, typedKey: typedKey) }

    func disconnectAI() { asking.disconnectAI() }

    var currentKey: String? { asking.currentKey }

    var languageModel: (any LanguageModel)? { asking.languageModel }

    func dismissAsk() { asking.dismissAsk() }

    func ask(_ sentence: String) { asking.ask(sentence) }

    func cancelAsk() { asking.cancelAsk() }

    func confirmPendingMemory() async { await asking.confirmPendingMemory() }

    func askEvergreen(_ sentence: String) async { await asking.askEvergreen(sentence) }
}
