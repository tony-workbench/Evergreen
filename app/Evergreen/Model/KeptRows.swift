import Foundation
import os

/// One element of a kept list, or of an engine's answer, read on its own: one that can't be read is said in the log and left out, and the rest stay.
struct KeptRow<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        do { value = try Value(from: decoder) } catch {
            Logger.model.failed("A row couldn't be read; it is left out", error, below: decoder.codingPath.count)
            value = nil
        }
    }
}

extension JSONDecoder {
    /// A kept list, row by row.
    func rows<Value: Decodable>(_ type: Value.Type, from data: Data) throws -> [Value] {
        try decode([KeptRow<Value>].self, from: data).compactMap(\.value)
    }
}

extension JSONValue {
    /// A list in an engine's answer, row by row; nil when it isn't a list.
    func rows<Value: Decodable>(_ type: Value.Type) -> [Value]? {
        decoded([KeptRow<Value>].self)?.compactMap(\.value)
    }
}

extension KeyedDecodingContainer {
    /// A kept list, row by row; nil when it isn't there or isn't a list.
    func rows<Value: Decodable>(_ type: Value.Type, _ key: Key, log: Logger = .model) -> [Value]? {
        field([KeptRow<Value>].self, key, log: log)?.compactMap(\.value)
    }

    /// A kept table, entry by entry.
    func entries<Value: Decodable>(_ type: Value.Type, _ key: Key, log: Logger = .model) -> [String: Value]? {
        field([String: KeptRow<Value>].self, key, log: log)?.compactMapValues(\.value)
    }
}
