import Foundation
import os

extension Logger {
    /// The app's model: the plan, the week, the rules and what is kept on the phone.
    static let model = Logger(subsystem: "com.evergreentraining.app", category: "model")
    /// Apple Health: reading the history and writing a finished home workout.
    static let health = Logger(subsystem: "com.evergreentraining.app", category: "health")
    /// The AI and the engines: the key kept on the phone, the bundles, and the answers from the network.
    static let agent = Logger(subsystem: "com.evergreentraining.app", category: "agent")

    /// `try?` that says what went wrong: the value, or nil with `failure` and the error in the log.
    func attempt<T>(_ failure: String, _ work: () throws -> T) -> T? {
        do {
            return try work()
        } catch {
            failed(failure, error)
            return nil
        }
    }

    /// What an error is, in fixed words that are safe to log in the open: its kind and code, and for a value that couldn't be
    /// read, where it sits. Never its message, which can hold a file path, an address or a piece of the text itself. `depth`
    /// leaves out that much of the way to it: the entries of a kept table can be named after the person's own places.
    static func reason(_ error: any Error, below depth: Int = 0) -> String {
        func place(_ context: DecodingError.Context) -> String { context.codingPath.dropFirst(depth).map(\.stringValue).joined(separator: ".") }
        switch error {
        case let failure as ModelFailure: return "ModelFailure.\(failure.description)"
        case DecodingError.typeMismatch(let type, let context): return "typeMismatch \(type) at \(place(context))"
        case DecodingError.valueNotFound(let type, let context): return "valueNotFound \(type) at \(place(context))"
        case DecodingError.keyNotFound(let key, let context): return "keyNotFound \(key.stringValue) at \(place(context))"
        case DecodingError.dataCorrupted(let context): return "dataCorrupted at \(place(context))"
        default:
            let error = error as NSError
            return "\(error.domain) \(error.code)"
        }
    }

    /// `failure` and the error in the log, for a `do`/`catch` around an `await`, which `attempt` can't take.
    func failed(_ failure: String, _ error: any Error, below depth: Int = 0) {
        self.error("\(failure, privacy: .public): \(Self.reason(error, below: depth), privacy: .public) \(String(describing: error), privacy: .private)")
    }
}

extension KeyedDecodingContainer {
    /// One saved field, read on its own so the rest still reads: nil when it is missing, and nil with the error in the log
    /// when it is there but can't be read.
    func field<T: Decodable>(_ type: T.Type, _ key: Key, log: Logger = .model) -> T? {
        log.attempt("A saved field (\(key.stringValue)) couldn't be read; it takes its default") {
            try decodeIfPresent(type, forKey: key)
        } ?? nil
    }
}
