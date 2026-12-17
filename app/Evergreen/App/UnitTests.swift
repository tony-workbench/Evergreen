import Foundation

/// The unit tests run inside the app, so on a real phone they run beside what the person keeps there. While they do, the
/// app opens on a made-up store, and nothing they make reads or changes the phone's own settings, reminders, earned screen
/// time or kept Apple Health history.
enum UnitTests {
    static let running = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    /// An empty settings store of its own.
    static func freshSettings() -> UserDefaults {
        let suite = "throwaway-\(UUID().uuidString)"
        guard let settings = UserDefaults(suiteName: suite) else { preconditionFailure("No settings store for \(suite)") }
        return settings
    }
}
