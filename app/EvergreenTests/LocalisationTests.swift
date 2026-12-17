import Foundation
import Testing

@testable import Evergreen

/// The words the person reads come from the string catalogs in Resources, so a translation only needs a new column there.
@MainActor
struct LocalisationTests {
    /// The catalog as it is in the source, by its keys.
    private struct Catalog: Decodable {
        struct Entry: Decodable {}
        let sourceLanguage: String
        let strings: [String: Entry]
    }

    private func catalog() throws -> Catalog {
        let file = UserFacingWordsTests.app.appending(path: "Resources/Localizable.xcstrings")
        return try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: file))
    }

    @Test(
        .needsAppSources, arguments: ["Add to plan", "What I remember", "Forget everything", "Daily memory update", "I plan your workouts around your week."])
    func theCatalogHoldsWhatTheScreensSay(key: String) throws {
        let catalog = try catalog()
        #expect(catalog.sourceLanguage == "en")
        #expect(catalog.strings[key] != nil)
    }

    /// Only the app's own copy of the catalog knows the word for one.
    @Test func aCountReadsRightForOneAndForMore() {
        #expect(String(localized: "\(1) models.") == "1 model.")
        #expect(String(localized: "\(12) models.") == "12 models.")
    }

    /// The system's prompts read InfoPlist.xcstrings before the Info.plist, so the two must say the same.
    @Test(arguments: [
        "CFBundleDisplayName", "NSCalendarsFullAccessUsageDescription", "NSHealthShareUsageDescription",
        "NSHealthUpdateUsageDescription", "NSLocationWhenInUseUsageDescription",
    ])
    func thePromptsSayWhatTheInfoPlistSays(key: String) throws {
        let plain = try #require(Bundle.main.infoDictionary?[key] as? String)
        let path = try #require(Bundle.main.path(forResource: "en", ofType: "lproj"), "The app has no English strings")
        let shown = try #require(Bundle(path: path)).localizedString(forKey: key, value: nil, table: "InfoPlist")
        #expect(shown == plain)
    }
}
