import Foundation
import SwiftData
import os

/// The store's shape, versioned so a later change can migrate what is saved. Its models are the ones in this folder:
/// before any of them changes, copy them in here as they are and give the new shape a version of its own. A store saved
/// with a shape that no version describes can't be opened.
enum StoreV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)
    static var models: [any PersistentModel.Type] { [Run.self, ActionRecord.self, LoggedWorkout.self] }
}

/// How one version of the store becomes the next. One version so far, so no steps.
enum StoreMigration: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [StoreV1.self] }
    static var stages: [MigrationStage] { [] }
}

/// Opens the app's store. It never crashes the app: a store that can't be
/// opened or migrated is set aside (kept for a month, renamed) and a fresh one started;
/// if even that fails, the old one is put back and the app runs on a stand-in
/// in memory. `startedFresh` says the app began again, and the app tells the person once.
///
/// The store is locked with the phone. While the phone is locked it can't be read, which says nothing about the store
/// itself: it is left alone, and the app runs on a stand-in in memory until it is unlocked (`AppModel.openWhatWasLocked`).
enum Storage {
    static let url = URL.applicationSupportDirectory.appending(path: "Evergreen.store")
    /// The store and the files SQLite keeps beside it.
    private static let suffixes = ["", "-shm", "-wal"]
    /// How long a store that couldn't be opened is kept.
    static let unreadableKept: TimeInterval = 30 * ClockUnits.day
    private static let unreadableMark = ".unreadable-"

    /// True when the saved store couldn't be used and the app began again.
    static var startedFresh: Bool { fresh.withLock { $0 } }
    private static let fresh = OSAllocatedUnfairLock(initialState: false)

    /// A store, and whether it only stands in for the saved one: while the phone is locked, or while nothing on disk opens.
    struct Opened {
        let container: ModelContainer
        var isStandIn = false
    }

    static func container(at url: URL = Storage.url) -> ModelContainer { open(at: url, unlocked: true).container }

    /// `unlocked` is whether the phone's protected files can be read now.
    static func open(at url: URL = Storage.url, unlocked: Bool) -> Opened {
        let schema = Schema(versionedSchema: StoreV1.self)
        let configuration = ModelConfiguration(schema: schema, url: url)
        guard unlocked, !isLocked(url) else { return standIn(schema) }
        if let container = open(schema, configuration) {
            Logger.model.notice("The store is open")
            lock(url)
            removeUnreadable(beside: url, olderThan: unreadableKept)
            return Opened(container: container)
        }
        // Locked while it was being opened: it may be a perfectly good store.
        guard !isLocked(url) else { return standIn(schema) }
        // Set the unreadable store aside rather than deleting it.
        let aside = setAside(url)
        if let container = open(schema, configuration) {
            Logger.model.notice("A fresh store is open")
            fresh.withLock { $0 = true }
            lock(url)
            return Opened(container: container)
        }
        // Nothing on disk works (no space, say), so it wasn't the old store's fault: it goes back, and the app runs on a
        // stand-in, which nothing is moved into, until a store can be opened.
        putBack(aside, to: url)
        Logger.model.error("No store on disk could be opened; the app runs in memory and tries again")
        return Opened(container: inMemory(schema), isStandIn: true)
    }

    private static func standIn(_ schema: Schema) -> Opened {
        Logger.model.notice("The store is locked with the phone; it is opened once the phone is unlocked")
        return Opened(container: inMemory(schema), isStandIn: true)
    }

    /// An in-memory store can't fail to open for a fixed schema.
    private static func inMemory(_ schema: Schema) -> ModelContainer {
        try! ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
    }

    /// The store on disk, opened and migrated; nil with the reason in the log.
    private static func open(_ schema: Schema, _ configuration: ModelConfiguration) -> ModelContainer? {
        Logger.model.attempt("The saved store couldn't be opened") {
            try ModelContainer(for: schema, migrationPlan: StoreMigration.self, configurations: configuration)
        }
    }

    /// The store is there, but the system won't let it be read: the phone is locked. A damaged store can still be read.
    static func isLocked(_ url: URL) -> Bool {
        files(of: url).contains(where: KeptFile.isLocked)
    }

    /// Locks the store and its side files with the phone. Done again after each save, since SQLite makes the side files anew.
    static func lock(_ url: URL) {
        for file in files(of: url) where KeptFile.exists(file) {
            _ = Logger.model.attempt("A store file couldn't be locked with the phone") { try KeptFile.lock(file) }
        }
    }

    static func files(of url: URL) -> [URL] {
        suffixes.map { URL(filePath: url.path(percentEncoded: false) + $0) }
    }

    /// Renames the store and its side files to `.unreadable-<time>`, and says what the store is called now. A side file that isn't there is skipped.
    static func setAside(_ url: URL) -> URL {
        let files = FileManager.default
        _ = Logger.model.attempt("The store's folder couldn't be made") {
            try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        let path = url.path(percentEncoded: false)
        let name = path + unreadableMark + "\(Int(Date().timeIntervalSince1970))"
        for suffix in suffixes where files.fileExists(atPath: path + suffix) {
            _ = Logger.model.attempt("The unreadable store couldn't be set aside") {
                let aside = URL(filePath: name + suffix)
                try files.moveItem(at: URL(filePath: path + suffix), to: aside)
                try KeptFile.lock(aside)
            }
        }
        return URL(filePath: name)
    }

    /// Undoes `setAside`: the store and its side files take the place of whatever a fresh one left there.
    static func putBack(_ aside: URL, to url: URL) {
        guard KeptFile.exists(aside) else { return }
        for (kept, place) in zip(files(of: aside), files(of: url)) {
            _ = Logger.model.attempt("The store set aside couldn't be put back") {
                try KeptFile.remove(place)
                if KeptFile.exists(kept) { try FileManager.default.moveItem(at: kept, to: place) }
            }
        }
    }

    /// Deletes the stores set aside longer than `age` ago; with 0, all of them ("Forget everything").
    static func removeUnreadable(beside url: URL = Storage.url, olderThan age: TimeInterval, now: Date = Date()) {
        let folder = url.deletingLastPathComponent()
        let mark = url.lastPathComponent + unreadableMark
        guard KeptFile.exists(folder) else { return }
        _ = Logger.model.attempt("The stores set aside couldn't be cleared") {
            for name in try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)) where name.hasPrefix(mark) {
                let digits = name.dropFirst(mark.count).prefix(while: \.isNumber)
                guard let made = TimeInterval(digits), now.timeIntervalSince1970 - made >= age else { continue }
                try FileManager.default.removeItem(at: folder.appending(path: name))
            }
        }
    }
}
