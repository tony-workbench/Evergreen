import Foundation
import os

/// Where the triggers keep their small facts: the running shoes, what was
/// already notified, what was shown for the first time, the last forecast.
/// One value per key, as JSON.
@MainActor
protocol TriggerStore: AnyObject {
    func data(for key: String) -> Data?
    func set(_ data: Data?, for key: String)
}

extension TriggerStore {
    func value<Value: Decodable>(_ type: Value.Type, for key: String) -> Value? {
        data(for: key).flatMap { data in
            Logger.model.attempt("What the checks kept under \(key) couldn't be read") { try JSONDecoder.contract.decode(type, from: data) }
        }
    }

    func save<Value: Encodable>(_ value: Value?, for key: String) {
        guard let value else {
            set(nil, for: key)
            return
        }
        guard let data = Logger.model.attempt("What the checks keep under \(key) couldn't be written", { try JSONEncoder.contract.encode(value) }) else {
            return
        }
        set(data, for: key)
    }
}

/// The app's store: one small file per key in Application Support/Triggers, locked with the phone and left out of the
/// backup. The checks only run while the phone is unlocked.
@MainActor
final class FileTriggerStore: TriggerStore {
    private let folder: URL

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "Triggers")) {
        self.folder = folder
    }

    func data(for key: String) -> Data? {
        let file = folder.appending(path: "\(key).json")
        guard KeptFile.exists(file) else { return nil }
        return Logger.model.attempt("\(key) couldn't be read") { try Data(contentsOf: file) }
    }

    func set(_ data: Data?, for key: String) {
        let file = folder.appending(path: "\(key).json")
        guard let data else {
            _ = Logger.model.attempt("\(key) couldn't be removed") { try KeptFile.remove(file) }
            return
        }
        _ = Logger.model.attempt("\(key) couldn't be saved") { try KeptFile.write(data, to: file) }
    }
}

/// The store as one round of checks is handed it. "Forget everything" closes it, so a check still waiting for an answer
/// then can't write what was forgotten; the next round gets a new one.
@MainActor
final class RoundTriggerStore: TriggerStore {
    let store: any TriggerStore
    private var isOpen = true

    init(_ store: any TriggerStore) { self.store = store }

    func close() { isOpen = false }
    func data(for key: String) -> Data? { isOpen ? store.data(for: key) : nil }
    func set(_ data: Data?, for key: String) { if isOpen { store.set(data, for: key) } }
}

/// A store that lives only as long as the model: tests, and a seeded launch.
@MainActor
final class MemoryTriggerStore: TriggerStore {
    private var values: [String: Data] = [:]

    func data(for key: String) -> Data? { values[key] }
    func set(_ data: Data?, for key: String) { values[key] = data }
}
