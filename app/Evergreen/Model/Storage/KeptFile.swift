import Darwin
import Foundation

/// How a file with anything about the person is kept: locked with the phone (it can't be opened while the phone is
/// locked), and left out of the backup when it can be made again.
enum KeptFile {
    /// Writes a file that can be made again: locked with the phone and not in the backup.
    static func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        try leaveOutOfBackup(url)
    }

    /// Locks a file that is already there with the phone.
    static func lock(_ url: URL) throws {
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path(percentEncoded: false))
    }

    static func leaveOutOfBackup(_ url: URL) throws {
        var values = URLResourceValues()
        var target = url
        values.isExcludedFromBackup = true
        try target.setResourceValues(values)
    }

    /// Locks a folder and everything in it; a file made in it later takes the folder's lock.
    static func lockFolder(_ folder: URL) throws {
        try lock(folder)
        let inside = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)
        while let file = inside?.nextObject() as? URL { try lock(file) }
        try leaveOutOfBackup(folder)
    }

    /// The file is there, but the system won't let it be read: the phone is locked. A damaged file can still be opened.
    static func isLocked(_ url: URL) -> Bool {
        let file = Darwin.open(url.path(percentEncoded: false), O_RDONLY | O_CLOEXEC)
        guard file >= 0 else { return errno == EPERM || errno == EACCES }
        close(file)
        return false
    }

    /// Whether files locked with the phone can be used now, found out by making one: a locked phone refuses that. Any other
    /// trouble (no space, say) isn't a lock.
    static func canLockedFilesBeUsed(in folder: URL = .temporaryDirectory) -> Bool {
        let probe = folder.appending(path: "lock-probe-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: probe) }
        do {
            try Data([1]).write(to: probe, options: .completeFileProtection)
            return true
        } catch {
            return (error as? CocoaError)?.code != .fileWriteNoPermission
        }
    }

    static func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }

    /// Deletes a file; one that isn't there is fine.
    static func remove(_ url: URL) throws {
        if exists(url) { try FileManager.default.removeItem(at: url) }
    }
}
