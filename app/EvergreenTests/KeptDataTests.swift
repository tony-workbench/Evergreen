import Foundation
import Security
import Testing

@testable import Evergreen

/// What outlives a launch or a failure outside the store: the Health history, the id secret, the Keychain after a new
/// install, and the notifications' count.
struct KeptDataTests {
    // MARK: Apple Health

    private func day(_ offset: Int, sleep: Double?, resting: Double?) -> HealthHistory.Day {
        HealthHistory.Day(date: Fixture.at(0, 0, dayOffset: offset), sleepMin: sleep, restingHeartRate: resting)
    }

    @Test func aFailedSleepOrHeartRateReadKeepsWhatWasThere() {
        let old = HealthHistory(days: [day(-40, sleep: 300, resting: 60), day(-2, sleep: 420, resting: 55), day(-1, sleep: 400, resting: 56)])
        var new = HealthHistory(days: [day(-1, sleep: nil, resting: 50)])
        new.sources = ["workouts": .init(count: 0), "sleep": .init(count: nil), "restingHeartRate": .init(count: 1)]
        let kept = new.keeping(old, from: Fixture.at(0, 0, dayOffset: -28))
        // Sleep as it was, within the days read; the heart rate only from the new read.
        #expect(kept.days == [day(-2, sleep: 420, resting: nil), day(-1, sleep: 400, resting: 50)])
        #expect(kept.sourcesText == "workouts empty, sleep failed, restingHeartRate read 1")

        new.sources?["sleep"] = .init(count: 0)
        #expect(new.keeping(old, from: Fixture.at(0, 0, dayOffset: -28)) == new, "read and found empty is empty")
    }

    @Test func aHistoryKeptBeforeTheSourcesStillReads() throws {
        let old = try JSONDecoder.contract.decode(HealthHistory.self, from: Data(#"{"workouts":[],"days":[]}"#.utf8))
        #expect(old.sources == nil && old.sourcesText == "not known")
    }

    // MARK: The id secret

    @Test func onlyAMissingSecretMakesANewOne() {
        var added: [String] = []
        let add = { (secret: String) in
            added.append(secret)
            return true
        }
        #expect(IdSecret.load(read: { .found("kept") }, add: add) == "kept")
        for status in [errSecInteractionNotAllowed, errSecNotAvailable, errSecAuthFailed] {
            #expect(IdSecret.load(read: { .unavailable(status) }, add: add) == nil)
        }
        #expect(added.isEmpty)
        let made = IdSecret.load(read: { .missing }, add: add)
        #expect(made?.count == 64 && added == [made])
        #expect(IdSecret.load(read: { .missing }, add: { _ in false }) == nil, "one that can't be kept isn't used")
    }

    // MARK: A new install

    @Test func aNewInstallClearsTheKeychainOnceAndOnlyWhenItCanTell() {
        let settings = UnitTests.freshSettings()
        var cleared = 0
        let clear = {
            cleared += 1
            return true
        }
        #expect(!FreshInstall.clearLeftovers(unlocked: false, settings: settings, files: [], clear: clear))
        #expect(cleared == 0 && !settings.bool(forKey: FreshInstall.markerKey), "a locked phone can't say")
        #expect(!FreshInstall.clearLeftovers(unlocked: true, settings: settings, files: [], clear: { false }))
        #expect(!settings.bool(forKey: FreshInstall.markerKey), "tried again at the next launch")
        #expect(FreshInstall.clearLeftovers(unlocked: true, settings: settings, files: [], clear: clear))
        #expect(!FreshInstall.clearLeftovers(unlocked: true, settings: settings, files: [], clear: clear))
        #expect(cleared == 1)
    }

    @Test func anAppAlreadyInUseKeepsItsKeychain() throws {
        let file = URL.temporaryDirectory.appending(path: "Evergreen-\(UUID().uuidString).store")
        try Data().write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let byFile = UnitTests.freshSettings()
        #expect(
            !FreshInstall.clearLeftovers(
                unlocked: true, settings: byFile, files: [file],
                clear: {
                    Issue.record("cleared")
                    return true
                }))
        #expect(byFile.bool(forKey: FreshInstall.markerKey))
        #expect([AIConnection.serviceKey, AIConnection.addressKey, AIModels.settingKey].allSatisfy(FreshInstall.usedKeys.contains))
        for key in FreshInstall.usedKeys {
            let settings = UnitTests.freshSettings()
            settings.set("x", forKey: key)
            #expect(
                !FreshInstall.clearLeftovers(
                    unlocked: true, settings: settings, files: [],
                    clear: {
                        Issue.record("cleared: \(key)")
                        return true
                    }))
        }
    }

    // MARK: An engine's answer

    @Test func aBadRowInAnEnginesAnswerLosesOnlyItself() throws {
        let session = PlanSession(
            id: "s-1", day: "2026-11-20", start: try #require(LocalTime("2026-11-20T18:00:00-08:00")), minutes: 30,
            activity: .run, intensity: "easy", reason: "Easy.", basedOn: [])
        #expect(JSONValue.array([["id": 7], .from(session)]).rows(PlanSession.self) == [session])
        #expect(JSONValue.string("not a list").rows(PlanSession.self) == nil)
    }

    /// A refusal that can't be read is still a refusal, and each hint stays with its own.
    @Test func aViolationThatCannotBeReadStillCounts() {
        let answer: JSONValue = [
            "ok": true, "violations": [["code": "load"], ["code": "rest_day", "text": "Friday is a rest day."]],
            "hints": [["fix": "less"], ["fix": "another day"]],
        ]
        let found = BundlePlanRules.violations(in: answer)
        #expect(found.map(\.code) == ["load", "rest_day"])
        #expect(found.last?.text == "Friday is a rest day. Fix: another day.")
        #expect(BundlePlanRules.violations(in: ["ok": true, "violations": []]).isEmpty)
        #expect(BundlePlanRules.violations(in: ["ok": false]).map(\.code) == ["check_failed"])
    }

    // MARK: Small things

    @Test func aPlaceNotUsedIsGivenBack() {
        let settings = UnitTests.freshSettings()
        for _ in 0..<NotificationBudget.maxPerDay { #expect(NotificationBudget.claim(on: "2026-11-19", in: settings)) }
        #expect(!NotificationBudget.claim(on: "2026-11-19", in: settings))
        NotificationBudget.release(on: "2026-11-19", in: settings)
        #expect(NotificationBudget.claim(on: "2026-11-19", in: settings))
        NotificationBudget.release(on: "2026-11-20", in: settings)
        #expect(NotificationBudget.sent(on: "2026-11-20", in: settings) == 0)
    }

    @Test func aKeptFileIsLeftOutOfTheBackup() throws {
        let file = URL.temporaryDirectory.appending(path: "kept-\(UUID().uuidString)/a.json")
        defer { try? FileManager.default.removeItem(at: file.deletingLastPathComponent()) }
        try KeptFile.write(Data("x".utf8), to: file)
        #expect(try URL(filePath: file.path(percentEncoded: false)).resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(!KeptFile.isLocked(file) && KeptFile.canLockedFilesBeUsed())
        try KeptFile.remove(file)
        try KeptFile.remove(file)
        #expect(!KeptFile.exists(file) && !KeptFile.isLocked(file), "a file that isn't there isn't locked")
    }

    @Test func theBuildNumberCanBeRead() {
        #expect(Int(AppVersion.build) != nil && AppVersion.label == "\(AppVersion.version) (\(AppVersion.build))")
    }
}
