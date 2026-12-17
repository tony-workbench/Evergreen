import CryptoKit
import Foundation
import Security
import os

/// The person's own key for an AI service. Kept only in the Keychain, which encrypts it with a key of this phone's own
/// hardware; it can be read only after the phone was unlocked once, and it isn't in a backup another phone can restore.
/// It is sent only to the service it was given for, never logged or put in an event, and
/// removed with one tap. The app shows "Connected" and the last four
/// characters, never the key.
///
/// Development only: an unsigned simulator build has no Keychain. There the
/// key is kept sealed with AES-GCM in Application Support, with the 32-byte
/// sealing key in its own owner-only file beside it, so a copied file
/// carries no usable key. That code exists only in a debug build for the simulator; every other build uses the Keychain alone.
struct AIKey: Sendable {
    /// The Keychain account, so tests can use their own.
    var account = "gemini_api_key"

    static let prefix = "enc:v1:"

    /// How the Keychain is asked for an account's value; a test gives its own.
    var lookUp: @Sendable (_ account: String) -> (status: OSStatus, data: Data?) = Self.keychain

    /// What looking for a key came to. A key that can't be read now (before the first unlock) is still there, so it is never
    /// taken for none.
    enum Reading: Equatable, Sendable {
        case key(String)
        case none
        case unreadable
    }

    /// The key, when there is one that can be read now.
    func load() -> String? {
        if case .key(let key) = read() { return key }
        return nil
    }

    func read() -> Reading {
        let (status, data) = lookUp(account)
        if status == errSecSuccess, let key = data.flatMap({ String(data: $0, encoding: .utf8) }), !key.isEmpty { return .key(key) }
        #if DEBUG && targetEnvironment(simulator)
            if status != errSecInteractionNotAllowed {
                // No Keychain on an unsigned simulator build: the sealed file stands in.
                guard Self.exists(sealedFile) else { return .none }
                let sealed = Logger.agent.attempt("The sealed key file couldn't be read") { try String(contentsOf: sealedFile, encoding: .utf8) }
                return sealed.flatMap(open).map(Reading.key) ?? .none
            }
        #endif
        // Found but empty, or not there.
        if status == errSecSuccess || status == errSecItemNotFound { return .none }
        Logger.agent.notice("A key couldn't be read from the Keychain now (status \(status))")
        return .unreadable
    }

    private static func keychain(_ account: String) -> (status: OSStatus, data: Data?) {
        var query = item(account)
        query[kSecReturnData as String] = true
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return (status, result as? Data)
    }

    /// What names an account's item in the Keychain.
    private static func item(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account]
    }

    /// Saves the key (whitespace trimmed) over the one before it, which stays when the new one can't be stored. False when
    /// it's empty or nothing could be stored.
    @discardableResult
    func save(_ key: String) -> Bool {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return false }
        let value: [String: Any] = [
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data(key.utf8),
        ]
        var status = SecItemUpdate(Self.item(account) as CFDictionary, value as CFDictionary)
        if status == errSecItemNotFound { status = SecItemAdd(Self.item(account).merging(value) { _, new in new } as CFDictionary, nil) }
        if status == errSecSuccess { return true }
        #if DEBUG && targetEnvironment(simulator)
            // No Keychain on an unsigned simulator build: the sealed file stands in. Nowhere else.
            guard let sealed = seal(key),
                Logger.agent.attempt(
                    "The sealed key file couldn't be written",
                    {
                        try Data(sealed.utf8).write(to: sealedFile, options: [.atomic, .completeFileProtection])
                    }) != nil
            else { return false }
            Self.ownerOnly(sealedFile)
            return true
        #else
            return false
        #endif
    }

    func remove() {
        SecItemDelete(Self.item(account) as CFDictionary)
        for file in [sealedFile, boxKeyFile] where Self.exists(file) {
            _ = Logger.agent.attempt("A key file couldn't be removed") { try FileManager.default.removeItem(at: file) }
        }
    }

    private static func exists(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) }

    /// "…a1b2": all the app ever shows of a key.
    static func lastFour(_ key: String) -> String { "…" + key.suffix(4) }

    // MARK: The sealed file (development builds without a Keychain)

    var sealedFile: URL { URL.applicationSupportDirectory.appending(path: "\(account).sealed") }
    var boxKeyFile: URL { URL.applicationSupportDirectory.appending(path: "\(account).boxkey") }

    /// AES-256: a 32-byte sealing key.
    private static let boxKeyBytes = 32

    /// The 32-byte sealing key, made once and kept in its own owner-only file.
    private func boxKey(create: Bool) -> SymmetricKey? {
        if Self.exists(boxKeyFile), let data = Logger.agent.attempt("The sealing key couldn't be read", { try Data(contentsOf: boxKeyFile) }),
            data.count == Self.boxKeyBytes
        {
            return SymmetricKey(data: data)
        }
        guard create else { return nil }
        _ = Logger.agent.attempt("The key folder couldn't be made") {
            try FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        }
        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }
        guard FileManager.default.createFile(atPath: boxKeyFile.path(percentEncoded: false), contents: data, attributes: [.posixPermissions: 0o600]) else {
            return nil
        }
        return key
    }

    /// "enc:v1:<base64 of nonce, ciphertext and tag>".
    func seal(_ text: String) -> String? {
        guard let key = boxKey(create: true),
            let box = Logger.agent.attempt("A value couldn't be sealed", { try AES.GCM.seal(Data(text.utf8), using: key, authenticating: Data(account.utf8)) }),
            let combined = box.combined
        else { return nil }
        return Self.prefix + combined.base64EncodedString()
    }

    /// The text of a sealed value; nil when it isn't one, was sealed with another key, or was changed.
    func open(_ value: String) -> String? {
        guard value.hasPrefix(Self.prefix), let raw = Data(base64Encoded: String(value.dropFirst(Self.prefix.count))),
            let key = boxKey(create: false),
            let data = Logger.agent.attempt(
                "A sealed value couldn't be opened (another key, or changed)",
                {
                    try AES.GCM.open(AES.GCM.SealedBox(combined: raw), using: key, authenticating: Data(account.utf8))
                })
        else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func ownerOnly(_ file: URL) {
        _ = Logger.agent.attempt("A key file couldn't be made owner-only") {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path(percentEncoded: false))
        }
    }
}
