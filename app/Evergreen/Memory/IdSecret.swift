import Foundation
import Security
import os

/// The per-install secret behind every opaque id the memory bundle sends
/// (`usr_`, `occ_`): HMAC under it, so an id can't be tied back to a
/// person or a workout. Made once and kept in the Keychain on this device.
/// Where the Keychain can't keep it (an unsigned simulator build has none), it's
/// kept in a file in Application Support instead, so the ids, and with them the
/// person's memory, stay the same from one launch to the next.
enum IdSecret {
    private static let account = "memory_id_secret"
    private static let length = 32
    private static let shortest = 16

    /// What the Keychain says about the secret.
    enum Saved: Equatable {
        case found(String)
        /// There is none: the one answer after which a new one is made.
        case missing
        /// It can't be told (the phone wasn't unlocked since it started, say). There may be one, so none is made.
        case unavailable(OSStatus)
    }

    /// The secret, made the first time. Nil when it can't be read or kept now: a new one would be a new identity, and the
    /// person's memory would be lost under the old one. The caller asks again later (`AppModel.openWhatWasLocked`).
    static func load(read: () -> Saved = readKeychain, add: (String) -> Bool = addToKeychain) -> String? {
        switch read() {
        case .found(let secret):
            return secret
        case .unavailable(let status):
            Logger.model.error("The id secret can't be read now (\(status, privacy: .public)); memory waits")
            return nil
        case .missing:
            var bytes = [UInt8](repeating: 0, count: length)
            guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
            let secret = bytes.map { String(format: "%02x", $0) }.joined()
            guard add(secret) else {
                Logger.model.error("The id secret couldn't be kept; memory waits")
                return nil
            }
            return secret
        }
    }

    private static func readKeychain() -> Saved {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, let secret = String(data: data, encoding: .utf8) { return .found(secret) }
        #if DEBUG && targetEnvironment(simulator)
            if let saved = readFile() { return .found(saved) }
            return .missing
        #else
            return status == errSecItemNotFound ? .missing : .unavailable(status)
        #endif
    }

    private static func addToKeychain(_ secret: String) -> Bool {
        let add: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecValueData as String: Data(secret.utf8),
        ]
        let isKept = SecItemAdd(add as CFDictionary, nil) == errSecSuccess
        #if DEBUG && targetEnvironment(simulator)
            // No Keychain on an unsigned simulator build: a file stands in there, and nowhere else.
            if !isKept {
                return Logger.model.attempt("The id secret's file couldn't be written") { try KeptFile.write(Data(secret.utf8), to: fileURL) } != nil
            }
        #endif
        return isKept
    }

    #if DEBUG && targetEnvironment(simulator)
        private static var fileURL: URL { URL.applicationSupportDirectory.appending(path: "memory-id-secret") }

        private static func readFile() -> String? {
            guard KeptFile.exists(fileURL) else { return nil }
            return Logger.model.attempt("The id secret's file couldn't be read") { try String(contentsOf: fileURL, encoding: .utf8) }
                .flatMap { $0.count >= shortest ? $0 : nil }
        }
    #endif
}
