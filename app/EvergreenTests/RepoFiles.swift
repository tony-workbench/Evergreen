import Foundation
import Testing

/// Where the tests find the files they read. On a phone only what was copied into the test bundle is there: the test data
/// (`EvergreenTests/Fixtures`), the contract's fixtures and its schemas. On a Mac the checkout itself is the fallback.
enum RepoFiles {
    private final class Marker {}

    private static let bundle = Bundle(for: Marker.self)
    private static let app = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    private static let contract = app.deletingLastPathComponent().appending(path: "contract")

    /// The app's own sources; only there in a checkout (`needsAppSources`).
    static let sources = app.appending(path: "Evergreen")
    static let hasSources = FileManager.default.fileExists(atPath: sources.appending(path: "Model/AppModel.swift").path)

    /// A file of `EvergreenTests/Fixtures`.
    static func fixture(_ file: String) -> URL {
        copied(file) ?? app.appending(path: "EvergreenTests/Fixtures/\(file)")
    }

    /// `contract/fixtures` and `contract/schemas`, copied in as whole folders.
    static let contractFixtures = copied("fixtures") ?? contract.appending(path: "fixtures")
    static let contractSchemas = copied("schemas") ?? contract.appending(path: "schemas")

    /// The bundled engines' code, from the sources or from the app itself.
    static func engine(_ path: String) throws -> String {
        let name = URL(filePath: path).lastPathComponent
        let file = hasSources ? sources.appending(path: path) : try #require(Bundle.main.url(forResource: name, withExtension: nil), "\(name)")
        return try String(contentsOf: file, encoding: .utf8)
    }

    private static func copied(_ name: String) -> URL? {
        guard let file = bundle.resourceURL?.appending(path: name), FileManager.default.fileExists(atPath: file.path) else { return nil }
        return file
    }
}

extension Trait where Self == ConditionTrait {
    /// For a test that reads the app's Swift sources, which aren't on a phone.
    static var needsAppSources: Self {
        .enabled(if: RepoFiles.hasSources, "It reads the app's source files, which are only in a checkout on a Mac.")
    }
}

struct RepoFilesTests {
    /// Wherever the tests run, the test bundle has what they need: nothing falls back to an empty history.
    @Test func theTestDataIsInTheTestBundle() throws {
        let here = Bundle(for: TestClock.self).bundleURL.path
        for file in ["jordan.json", "open-meteo-recorded-dry.json", "open-meteo-wet-all-day.json", "open-meteo-wet-morning.json"] {
            #expect(RepoFiles.fixture(file).path.hasPrefix(here), "\(file)")
        }
        #expect(RepoFiles.contractFixtures.path.hasPrefix(here) && RepoFiles.contractSchemas.path.hasPrefix(here))
        #expect(!PersonaFixture.load("jordan", storyDay: Fixture.storyDay, calendar: Fixture.calendar).workouts.isEmpty)
    }
}
