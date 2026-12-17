import Foundation
import JavaScriptCore
import os

/// Runs one of the engine bundles (memory, plan rules, calendar) in
/// JavaScriptCore. Every engine works the same way: its functions are
/// globals that take one JSON string and return one JSON string, and never
/// throw; a failure is `{"ok": false, "error": {"code", "text"}}`.
actor JSBundle {
    private let resource: String
    private let bundle: Bundle
    private let prepare: @Sendable (JSContext) -> Void
    /// Loaded at the first call, on this actor, so nothing waits for it at launch.
    private lazy var context: JSContext? = load()

    /// `prepare` runs on the fresh context before the script, for a host object the bundle expects to find.
    init(resource: String, bundle: Bundle = .main, prepare: @escaping @Sendable (JSContext) -> Void = { _ in }) {
        self.resource = resource
        self.bundle = bundle
        self.prepare = prepare
    }

    /// Whether the bundle loaded and sets every one of these globals.
    func has(_ globals: [String]) -> Bool {
        guard let context else { return false }
        return globals.allSatisfy { context.objectForKeyedSubscript($0)?.isObject == true }
    }

    /// A fresh context with the bundle's script evaluated; nil when the script is missing or throws.
    private func load() -> JSContext? {
        guard let url = bundle.url(forResource: resource, withExtension: "js"),
            let script = Logger.agent.attempt("The \(resource) engine couldn't be read", { try String(contentsOf: url, encoding: .utf8) }),
            let context = JSContext()
        else { return nil }
        prepare(context)
        context.evaluateScript(script)
        if let thrown = context.exception {
            Logger.agent.error(
                "The \(self.resource, privacy: .public) engine didn't load: \(thrown.objectForKeyedSubscript("name")?.toString() ?? "", privacy: .public) \(thrown.toString() ?? "", privacy: .private)"
            )
            return nil
        }
        return context
    }

    /// The code of a call that gave nothing to read.
    static let noAnswer = "NoAnswer"

    /// Calls a global. A missing bundle, a missing global or an answer that can't be read comes back as an error value, like
    /// the engine's own failures. Every failure is logged as engine, function and code; the engine's words stay private.
    func call(_ name: String, _ arguments: JSONValue = [:]) -> JSONValue {
        guard let function = context?.objectForKeyedSubscript(name), function.isObject,
            let answer = function.call(withArguments: [arguments.text])?.toString().flatMap(JSONValue.parse)
        else {
            logFailure(name, code: Self.noAnswer)
            return ["ok": false, "error": ["code": .string(Self.noAnswer), "text": .string(String(localized: "That didn’t work just now."))]]
        }
        if answer["ok"] == .bool(false) { logFailure(name, code: answer["error"]?["code"]?.string ?? "no code") }
        return answer
    }

    private func logFailure(_ function: String, code: String) {
        Logger.agent.error("The \(self.resource, privacy: .public) engine failed in \(function, privacy: .public): \(code, privacy: .public)")
    }
}

extension JSONValue {
    /// Whether an engine's answer is a success.
    var isOK: Bool { self["ok"] == .bool(true) }

    /// Any Codable value as JSON.
    static func from(_ value: some Encodable) -> JSONValue {
        Logger.agent.attempt("A value couldn't be turned into JSON") {
            try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(value))
        } ?? .null
    }

    /// This JSON as a Codable value; nil when it doesn't fit, which callers use to tell shapes apart, so it is noted at
    /// debug level only.
    func decoded<T: Decodable>(_ type: T.Type = T.self) -> T? {
        do {
            return try JSONDecoder().decode(T.self, from: JSONEncoder().encode(self))
        } catch {
            Logger.agent.debug("JSON didn't fit \(String(describing: T.self), privacy: .public): \(Logger.reason(error), privacy: .public)")
            return nil
        }
    }
}
