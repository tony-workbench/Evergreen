import CryptoKit
import Foundation
import Testing
@testable import Evergreen

/// Google Calendar: the sign-in, what is asked for and read, and what the app does with it. Google is a script here.
@MainActor
@Suite struct GoogleCalendarTests {
    private typealias Answer = ScriptedNetwork.Answer
    private static let client = GoogleClient(id: "123-abc.apps.googleusercontent.com")!
    private static let scope = "https://www.googleapis.com/auth/calendar.readonly"
    private static let signedIn = Answer(status: 200, body: #"{"access_token":"pass-1","expires_in":3600,"refresh_token":"lasting-1","scope":"\#(scope)"}"#)
    private static let renewed = Answer(status: 200, body: #"{"access_token":"pass-2","expires_in":3600,"scope":"\#(scope)"}"#)
    private static let calendars = Answer(status: 200, body: #"{"items":[{"id":"me@example.com","summary":"Me","primary":true,"selected":true},{"id":"classes@group.calendar.google.com","summary":"Classes","selected":true},{"id":"old","summary":"Old"},{"id":"en.usa#holiday@group.v.calendar.google.com","summary":"Holidays","selected":true},{"id":"plan","summary":"Evergreen","selected":true}]}"#)
    private static func events(_ items: String) -> Answer { Answer(status: 200, body: #"{"items":[\#(items)]}"#) }
    private static let lunch = #"{"status":"confirmed","start":{"dateTime":"2026-11-19T12:00:00-08:00"},"end":{"dateTime":"2026-11-19T13:00:00-08:00"}}"#
    private static let away = #"{"status":"confirmed","location":"1 Market St","start":{"dateTime":"2026-11-20T18:00:00Z"},"end":{"dateTime":"2026-11-20T20:00:00Z"}}"#
    private static let none = events("")

    private struct Rig { let google: GoogleCalendar; let script: ScriptedNetwork.Script; let clock: TestClock; let signIn: AIKey; let file: URL }

    private func rig(_ answers: [Answer], signedIn: Bool = false, inFront: Bool = false, settings: UserDefaults? = nil) -> Rig {
        let net = ScriptedNetwork.session(answers), clock = TestClock(Clocks.morning)
        let signIn = AIKey(account: "google-test-\(UUID().uuidString)"), file = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).json")
        if signedIn { signIn.save("lasting-1") }
        return Rig(google: GoogleCalendar(client: Self.client, session: net.session, signIn: signIn, file: file, clock: { clock.now }, inFront: { inFront }, settings: settings, patience: .seconds(300)),
                   script: net.script, clock: clock, signIn: signIn, file: file)
    }

    /// The person signs in on Google's page: the answer carries the question's own state.
    private func yes(_ page: URL, _ scheme: String) -> URL {
        let state = URLComponents(url: page, resolvingAgainstBaseURL: false)!.queryItems!.first { $0.name == "state" }!.value!
        return URL(string: "\(scheme):/oauth2redirect?state=\(state)&code=4%2Fonce")!
    }

    private func clean(_ rig: Rig) { rig.signIn.remove(); try? FileManager.default.removeItem(at: rig.file) }

    @Test func onlyAnIOSClientIdCounts() {
        #expect(Self.client.scheme == "com.googleusercontent.apps.123-abc" && Self.client.redirect == "com.googleusercontent.apps.123-abc:/oauth2redirect")
        for bad in ["", "123", "$(GOOGLE_CLIENT_ID)", ".apps.googleusercontent.com"] { #expect(GoogleClient(id: bad) == nil) }
    }

    @Test func theSignInAsksToReadOnlyAndKeepsItsProofOnThePhone() throws {
        let question = GoogleSignIn(client: Self.client), page = try #require(question.page)
        let items = try #require(URLComponents(url: page, resolvingAgainstBaseURL: false)?.queryItems)
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        #expect(page.host() == "accounts.google.com" && value("scope") == Self.scope && value("code_challenge_method") == "S256")
        #expect(question.verifier.count == 43 && !page.absoluteString.contains(question.verifier))
        let hash = Data(SHA256.hash(data: Data(question.verifier.utf8))).base64EncodedString()
        #expect(value("code_challenge") == hash.replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: ""))
        #expect(GoogleSignIn(client: Self.client).verifier != question.verifier)
    }

    @Test func anAnswerToAnotherQuestionIsRefused() {
        let question = GoogleSignIn(client: Self.client), here = "com.googleusercontent.apps.123-abc:/oauth2redirect"
        #expect(throws: GoogleFailure.unreadable) { try question.code(in: URL(string: "\(here)?state=other&code=x")!) }
        #expect(throws: GoogleFailure.unreadable) { try question.code(in: URL(string: "other:/oauth2redirect?state=\(question.state)&code=x")!) }
        #expect(throws: GoogleFailure.notAllowed) { try question.code(in: URL(string: "\(here)?state=\(question.state)&error=access_denied")!) }
        #expect(throws: Never.self) { try question.code(in: URL(string: "\(here)?state=\(question.state)&code=x")!) }
    }

    @Test func connectingReadsTheTickedCalendarsWithoutTitles() async throws {
        let rig = rig([Self.signedIn, Self.calendars, Self.events(Self.lunch), Self.events(Self.lunch + "," + Self.away)])
        defer { clean(rig) }
        #expect(await rig.google.connect { self.yes($0, $1) })
        #expect(rig.google.standing == .on && rig.google.account == "me@example.com" && rig.google.problem == nil)
        #expect(rig.signIn.load() == "lasting-1")
        let events = await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar)
        // The same lunch on two calendars counts once.
        #expect(events.busy == [Busy(start: Fixture.at(12), end: Fixture.at(13)),
                                Busy(start: Fixture.at(10, 0, dayOffset: 1), end: Fixture.at(12, 0, dayOffset: 1), place: .text("1 Market St"))])
        let sent = rig.script.requests
        #expect(sent.count == 4 && sent[0].body.contains("code=4%2Fonce") && sent[0].body.contains("code_verifier=") && !sent[0].body.contains("secret"))
        #expect(sent[3].url.contains("classes%40group%2Ecalendar%2Egoogle%2Ecom"))
        for request in sent[1...] {
            #expect(request.headers["Authorization"] == "Bearer pass-1" && !request.url.contains("pass-1"))
            if request.url.contains("/events?") { #expect(!request.url.contains("summary") && !request.url.contains("description")) }
        }
        // What is kept holds no sign-in.
        let kept = try String(contentsOf: rig.file, encoding: .utf8)
        #expect(!kept.contains("lasting-1") && !kept.contains("pass-1"))
    }

    @Test func aNoOrAClosedPageConnectsNothing() async {
        let closed = rig([])
        #expect(await !closed.google.connect { _, _ in throw CancellationError() })
        #expect(closed.google.standing == .off && closed.google.problem == nil && !closed.google.connecting)
        // A page that couldn't be shown is said.
        struct NoPage: Error {}
        #expect(await !closed.google.connect { _, _ in throw NoPage() })
        #expect(closed.google.problem != nil)
        // Signed in, but the calendar left unticked on Google's page.
        let without = rig([Answer(status: 200, body: #"{"access_token":"p","expires_in":3600,"refresh_token":"r","scope":"openid"}"#)])
        #expect(await !without.google.connect { self.yes($0, $1) })
        #expect(without.google.problem == GoogleFailure.notAllowed.words && without.signIn.load() == nil && without.google.standing == .off)
    }

    @Test(arguments: [
        (#"{"status":"cancelled","start":{"dateTime":"2026-11-19T12:00:00-08:00"},"end":{"dateTime":"2026-11-19T13:00:00-08:00"}}"#, false, false),
        (#"{"attendees":[{"self":true,"responseStatus":"declined"}],"location":"Far","start":{"dateTime":"2026-11-19T12:00:00-08:00"},"end":{"dateTime":"2026-11-19T13:00:00-08:00"}}"#, false, false),
        (#"{"attendees":[{"self":true,"responseStatus":"tentative"}],"start":{"dateTime":"2026-11-19T12:00:00-08:00"},"end":{"dateTime":"2026-11-19T13:00:00-08:00"}}"#, true, false),
        (#"{"transparency":"transparent","location":"Far","start":{"dateTime":"2026-11-19T12:00:00-08:00"},"end":{"dateTime":"2026-11-19T13:00:00-08:00"}}"#, false, true),
        (#"{"eventType":"workingLocation","location":"Home","start":{"date":"2026-11-19"},"end":{"date":"2026-11-20"}}"#, false, false),
        (#"{"location":"Tahoe","start":{"date":"2026-11-19"},"end":{"date":"2026-11-21"}}"#, false, true),
        (#"{"start":{"date":"2026-11-19"},"end":{"date":"2026-11-20"}}"#, false, false),
    ]) func eachKindOfEventCountsForWhatItIs(_ json: String, busy: Bool, placed: Bool) throws {
        let read = GoogleEvent(try #require(JSONValue.parse(json))).reading(in: Fixture.calendar)
        #expect((read.busy != nil) == busy && (read.placed != nil) == placed)
        if json.contains("Tahoe") { #expect(read.placed?.start == Fixture.at(0) && read.placed?.end == Fixture.at(0, 0, dayOffset: 2)) }
    }

    @Test func aLaterReadingRenewsThePassAndAFreshOneIsKept() async {
        let rig = rig([Self.renewed, Self.calendars, Self.events(Self.lunch), Self.none, Self.calendars, Self.none, Self.none], signedIn: true)
        defer { clean(rig) }
        func read() async -> Int { await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar).busy.count }
        #expect(await read() == 1)
        #expect(await read() == 1 && rig.script.requests.count == 4, "a reading minutes old isn't made again")
        rig.clock.now = Fixture.at(9, 10)
        #expect(await read() == 0 && rig.script.requests.count == 7, "the pass still holds")
    }

    @Test func withoutNetworkTheLastReadingStandsAndAnEndedSignInIsSaid() async {
        let rig = rig([Self.renewed, Self.calendars, Self.events(Self.lunch), Self.none], signedIn: true)
        defer { clean(rig) }
        _ = await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar)
        rig.clock.now = Fixture.at(11)
        #expect(await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar).busy.count == 1 && rig.google.standing == .on)
        // Opened again offline: what was kept on the phone.
        let again = GoogleCalendar(client: Self.client, session: ScriptedNetwork.session([]).session, signIn: rig.signIn, file: rig.file, clock: { Fixture.at(11) }, inFront: { false }, settings: nil, patience: .seconds(300))
        #expect(await again.events(from: Fixture.at(0), calendar: Fixture.calendar).busy.count == 1 && again.account == "me@example.com")
        rig.script.then([Answer(status: 400, body: #"{"error":"invalid_grant"}"#)])
        rig.clock.now = Fixture.at(12)
        #expect(await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar).busy.count == 1 && rig.google.standing == .ended)
    }

    @Test func disconnectingForgetsItHereAndAtGoogle() async throws {
        let rig = rig([Self.renewed, Self.calendars, Self.events(Self.lunch), Self.none, Answer(status: 200, body: "{}")], signedIn: true)
        defer { clean(rig) }
        _ = await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar)
        #expect(FileManager.default.fileExists(atPath: rig.file.path(percentEncoded: false)))
        let refresh = rig.google.disconnect()
        #expect(rig.script.requests.count == 4, "gone here before Google is told")
        // Ending the old sign-in would end a new one with it.
        #expect(rig.google.ending)
        #expect(await !rig.google.connect { self.yes($0, $1) })
        await rig.google.endAtGoogle(try #require(refresh))
        #expect(rig.google.problem == nil && !rig.google.ending)
        #expect(rig.google.standing == .off && rig.signIn.load() == nil && rig.google.account == nil)
        #expect(!FileManager.default.fileExists(atPath: rig.file.path(percentEncoded: false)))
        #expect(await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar) == GoogleCalendar.Events())
        #expect(rig.script.requests.last?.url == "https://oauth2.googleapis.com/revoke" && rig.script.requests.last?.body == "token=lasting-1")
    }

    @Test func aPassEndedEarlyIsRenewedOnceBeforeTheSignInIsDoubted() async {
        let early = Answer(status: 401, body: "{}")
        let rig = rig([Self.renewed, early, Self.renewed, Self.calendars, Self.events(Self.lunch), Self.none], signedIn: true)
        defer { clean(rig) }
        #expect(await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar).busy.count == 1 && rig.google.standing == .on)
    }

    @Test func aConnectionThatFailsLeavesNoSignInAtGoogle() async {
        let rig = rig([Self.signedIn, Answer(status: 503, body: "{}"), Answer(status: 200, body: "{}")])
        #expect(await !rig.google.connect { self.yes($0, $1) })
        #expect(rig.google.problem != nil && rig.signIn.load() == nil)
        #expect(rig.script.requests.last?.url == "https://oauth2.googleapis.com/revoke")
    }

    @Test func disconnectingOfflineSaysWhereToEndItAtGoogle() async throws {
        let rig = rig([], signedIn: true)
        let refresh = try #require(rig.google.disconnect())
        await rig.google.endAtGoogle(refresh)
        #expect(rig.google.standing == .off && rig.signIn.load() == nil && rig.google.problem?.contains("Google Account") == true)
    }

    @Test func aSignInLeftFromADeletedAppIsNotTakenUpAgain() async throws {
        let settings = try #require(UserDefaults(suiteName: "google-\(UUID().uuidString)"))
        let rig = rig([], signedIn: true, settings: settings)
        #expect(rig.google.standing == .off)
        #expect(await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar) == GoogleCalendar.Events())
        #expect(rig.google.standing == .off && rig.signIn.load() == nil && rig.script.requests.isEmpty)
    }

    @Test func aFreshWeekWaitsForANewReading() async {
        let rig = rig([Self.renewed, Self.calendars, Self.events(Self.lunch), Self.none, Self.calendars, Self.none, Self.none], signedIn: true, inFront: true)
        defer { clean(rig) }
        #expect(await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar).busy.count == 1)
        #expect(await rig.google.events(from: Fixture.at(0), calendar: Fixture.calendar, fresh: true).busy.isEmpty)
    }

    @Test func aSlowReadingIsNotWaitedForForever() async {
        let signIn = AIKey(account: "google-test-\(UUID().uuidString)")
        signIn.save("lasting-1")
        defer { signIn.remove() }
        let google = GoogleCalendar(client: Self.client, session: ScriptedNetwork.session([Self.renewed]).session, signIn: signIn, file: nil,
                                    inFront: { false }, settings: nil, patience: .zero)
        #expect(await google.events(from: Fixture.at(0), calendar: Fixture.calendar) == GoogleCalendar.Events() && google.standing == .on)
    }

    @Test func anEventOnBothCalendarsCountsOnce() {
        let here = Busy(start: Fixture.at(12), end: Fixture.at(13)), there = Busy(start: Fixture.at(12), end: Fixture.at(13), place: .text("Cafe"))
        #expect(Busy.together([here], [there]) == [there])
        #expect(Busy.together([there], [Busy(start: Fixture.at(8), end: Fixture.at(13))]).count == 2)
    }

    /// Events only in Google keep the plan clear, and make a day away from home a day out.
    @Test func thePlanFollowsGoogleToo() async throws {
        let signed = rig([Self.renewed, Self.calendars, Self.events(Self.lunch), Self.events(Self.away)], signedIn: true)
        defer { clean(signed) }
        let app = try AppRig(.init(google: signed.google))
        app.model.userRules.isOn = true
        app.model.userRules.restWeekdays = []
        await app.model.refreshBusy()
        #expect(app.model.busyNow.count == 2 && !app.model.calendarLooksEmpty)
        #expect(app.model.dayKinds["2026-11-20"] == .out && app.model.dayKinds["2026-11-19"] == .home)
        // A workout added before that day was known to be out is no longer the next one.
        func add(_ id: String, _ start: Date) {
            app.model.record(AgentAction(id: "add-\(id)", kind: .addWorkout, planItemId: id, before: nil,
                                         after: Slot(start: start, end: start.addingTimeInterval(1200), activityType: "TraditionalStrengthTraining"), reason: "", createdAt: Fixture.at(9)))
            app.model.save()
        }
        add("friday", Fixture.at(12, 0, dayOffset: 1))
        #expect(app.model.plan.map(\.id) == ["friday"] && app.model.nextWorkout == nil)
        add("sunday", Fixture.at(12, 0, dayOffset: 3))
        #expect(app.model.nextWorkout?.id == "sunday")
    }
}
