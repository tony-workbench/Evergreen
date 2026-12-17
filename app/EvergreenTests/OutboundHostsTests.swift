import Foundation
import Testing

@testable import Evergreen

/// The app talks to the one AI service the person chose, to the keyless
/// forecast, and to Google once its calendar is connected. Every web address in the app's sources and in the three bundled
/// engines is checked against a short list. The services' addresses are all in
/// one file; the pages where a key is made are only ever opened in the browser.
struct OutboundHostsTests {
    static let forecast = "api.open-meteo.com"
    /// Google Calendar: the sign-in page, the sign-in itself, and the events.
    static let google: Set<String> = ["accounts.google.com", "oauth2.googleapis.com", "www.googleapis.com"]
    /// Hosts of the AI services to choose from.
    static let services = Set(AIService.allCases.compactMap { URL(string: $0.address)?.host() })
    /// Hosts only opened in Safari from a button the person taps.
    static let opened = Set(AIService.allCases.compactMap { $0.keyPage?.host() })

    static func hosts(in text: String) -> Set<String> {
        Set(text.matches(of: /https?:\/\/([A-Za-z0-9.\-]+\.[A-Za-z]{2,})/).map { String($0.1).lowercased() })
    }

    static func scan(_ extensions: [String]) throws -> (found: [String: Set<String>], scanned: Int, text: String) {
        let files = try #require(FileManager.default.enumerator(at: UserFacingWordsTests.app, includingPropertiesForKeys: nil))
        var found: [String: Set<String>] = [:]
        var scanned = 0
        var all = ""
        for case let file as URL in files where extensions.contains(file.pathExtension) {
            guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
            scanned += 1
            all += text
            for host in hosts(in: text) { found[host, default: []].insert(file.lastPathComponent) }
        }
        return (found, scanned, all)
    }

    @Test(.needsAppSources) func theAppCanOnlyReachTheAIServicesTheForecastAndGoogleCalendar() throws {
        let app = try Self.scan(["swift", "plist"])
        #expect(app.scanned > 100)
        #expect(
            Self.services == [
                "generativelanguage.googleapis.com", "fal.run", "api.openai.com", "api.anthropic.com", "openrouter.ai", "api.deepseek.com",
                "api.x.ai", "api.moonshot.ai", "dashscope-intl.aliyuncs.com", "open.bigmodel.cn", "api.minimax.io",
            ])
        // Addresses that are only names in XML headers, not places anything is sent.
        let inert: Set<String> = ["www.apple.com", "developer.apple.com", "www.w3.org"]
        let known = Self.services.union(Self.opened).union(inert).union([Self.forecast]).union(Self.google)
        let others = app.found.keys.filter { !known.contains($0) }.sorted()
        #expect(others.isEmpty, "\(others.map { "\($0) in \(app.found[$0]!.sorted())" })")
        // Each is written in one place only.
        for host in Self.services.union(Self.opened) where app.found[host] != nil {
            #expect(app.found[host] == ["AIService.swift"], "\(host)")
        }
        #expect(app.found[Self.forecast] == ["ForecastClient.swift"])
        for host in Self.google { #expect(app.found[host]?.isSubset(of: ["GoogleSignIn.swift", "GoogleCalendarAPI.swift"]) == true, "\(host)") }
    }

    @Test func theBundledEnginesCannotReachAnything() throws {
        // The three the app has, by name; in a checkout there is no fourth.
        let engines = try EngineWordsTests.files.map(RepoFiles.engine).joined()
        if RepoFiles.hasSources { #expect(try Self.scan(["js"]).scanned == EngineWordsTests.files.count) }
        // They run in JavaScriptCore, which has no network; and they don't ask for one.
        for api in ["fetch(", "XMLHttpRequest", "WebSocket", "sendBeacon", "importScripts", "EventSource"] {
            #expect(!engines.contains(api), "\(api) in a bundle")
        }
        // No web address is in them at all, even as data.
        let others = Self.hosts(in: engines).sorted()
        #expect(others.isEmpty, "\(others.count) hosts, such as \(others.prefix(3))")
    }

    @Test(.needsAppSources) func noAIServiceIsNamedOutsideTheListOfServices() throws {
        let files = try #require(FileManager.default.enumerator(at: UserFacingWordsTests.app, includingPropertiesForKeys: nil))
        let names = ["anthropic", "claude", "openai", "openrouter", "deepseek", "amplitude", "harness"]
        var found: [String] = []
        var read = 0
        // AIService is the list to choose from, ChatClient has what differs between them, and ShownText lists words a model must not say to the person.
        let places: Set<String> = ["AIService.swift", "ChatClient.swift", "ShownText.swift"]
        for case let file as URL in files where file.pathExtension == "swift" && !places.contains(file.lastPathComponent) {
            let text = try String(contentsOf: file, encoding: .utf8).lowercased()
            read += 1
            for name in names where text.range(of: "\\b\(name)\\b", options: .regularExpression) != nil {
                found.append("\(name) in \(file.lastPathComponent)")
            }
        }
        #expect(read > 100)
        #expect(found.isEmpty, "\(found)")
    }
}
