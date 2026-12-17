import Foundation

/// The version and build of this copy of the app, for Settings and for a report of what went wrong.
/// The build number (`CURRENT_PROJECT_VERSION`) goes up by one for every build given to anyone; app/README.md has the rule.
enum AppVersion {
    static var version: String { text("CFBundleShortVersionString") }
    static var build: String { text("CFBundleVersion") }
    /// "0.1.0 (2)"
    static var label: String { "\(version) (\(build))" }

    private static func text(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "?"
    }
}
