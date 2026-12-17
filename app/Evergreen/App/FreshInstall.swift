import Foundation
import Security
import os

/// iOS keeps an app's Keychain items when the app is deleted, so an AI key or a Google sign-in would still be there after
/// the app was deleted and installed again. The first launch of a fresh install clears them.
enum FreshInstall {
    /// Set at the first launch that could tell; it goes with the app, unlike the Keychain.
    static let markerKey = "installed"
    /// Settings that only an app already in use has, the AI connection's own among them: a key is never cleared while the
    /// settings still say what it is for. One of them, the store or one of the folders means this is an update.
    static let usedKeys = [
        "onboarded_once", "onboarding_step", UserRules.storeKey, "google_calendar_connected", WorkoutLog.oldKey,
        HomeWeek.key, NotificationBudget.sentKey, MemoryModel.lastUpdateKey, WeekCache.storeKey,
        AIConnection.serviceKey, AIConnection.addressKey, AIModels.settingKey, AIUsage.storeKey,
    ]

    /// What an app already in use leaves in Application Support.
    static var usedFiles: [URL] {
        [Storage.url, HealthHistory.cacheURL] + ["Memory", "Triggers"].map { URL.applicationSupportDirectory.appending(path: $0) }
    }

    /// Clears what a deleted app left, once. A locked phone can't show its files, so nothing is decided then; the next
    /// launch with the phone unlocked decides. True when it cleared.
    @discardableResult
    static func clearLeftovers(
        unlocked: Bool, settings: UserDefaults = .standard, files: [URL] = usedFiles,
        clear: () -> Bool = clearKeychain
    ) -> Bool {
        guard unlocked, !settings.bool(forKey: markerKey) else { return false }
        let isInUse = files.contains(where: KeptFile.exists) || usedKeys.contains { settings.object(forKey: $0) != nil }
        guard isInUse || clear() else { return false }
        settings.set(true, forKey: markerKey)
        return !isInUse
    }

    /// This app's own passwords and keys; no other app's can be reached.
    private static func clearKeychain() -> Bool {
        let status = SecItemDelete([kSecClass as String: kSecClassGenericPassword] as CFDictionary)
        Logger.model.notice("First launch of this install: the Keychain was cleared (\(status, privacy: .public))")
        // An unsigned build has no Keychain (-34018): nothing is there to clear.
        return [errSecSuccess, errSecItemNotFound, errSecMissingEntitlement].contains(status)
    }
}
