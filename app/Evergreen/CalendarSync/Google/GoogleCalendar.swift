import AuthenticationServices
import Foundation
import Observation
import UIKit
import os

/// The person's Google Calendar, read straight from Google, for events that aren't on the iPhone's own calendar. The
/// sign-in is kept in the Keychain (`AIKey`), never in a file. The times and places last read are kept on this phone,
/// locked with it, so a week can be planned offline. Nothing is ever written to Google.
@Observable
@MainActor
final class GoogleCalendar {
    enum Standing: Equatable {
        case off
        case on
        /// The sign-in ended at Google: the person has to sign in again.
        case ended
    }

    /// What was read: timed events that take up time, and the rest that only have a place.
    struct Events: Codable, Equatable, Sendable {
        var busy: [Busy] = []
        var placed: [Busy] = []
        /// Set when Google had more events than were read: from here on, what is free isn't known.
        var unreadFrom: Date?

        /// The time nothing is known about, up to the end of what is asked for: it is never planned as free.
        func unread(from day: Date, calendar: Calendar) -> [Busy] {
            guard let unreadFrom, let end = calendar.date(byAdding: .day, value: GoogleCalendar.window, to: day), unreadFrom < end else { return [] }
            return [Busy(start: max(unreadFrom, day), end: end)]
        }
    }

    /// The last reading, with whose calendar it is and the day it starts on.
    private struct Kept: Codable {
        var events: Events
        var from: Date
        var readAt: Date
        var account: String?
    }

    /// How far ahead events are read, as on the phone's own calendar.
    fileprivate nonisolated static let window = 21
    /// A reading this young is used as it is.
    private static let fresh: TimeInterval = 5 * 60
    /// How long to let Google be after a reading that failed.
    private static let pause: TimeInterval = 30

    private(set) var standing: Standing
    private(set) var connecting = false
    /// A sign-in is being ended at Google. Until then a new one would be ended with it, so connecting waits.
    private(set) var ending = false
    /// Why the last try to connect, or the last reading, failed, in the app's words. A good reading clears it.
    private(set) var problem: String?
    /// Whose calendar it is: the account's address.
    private(set) var account: String?

    /// Called when a reading made behind the screen brought something new.
    @ObservationIgnored var onChange: (@MainActor () -> Void)?
    /// Nil in a build without a client id: Google Calendar isn't offered.
    @ObservationIgnored let client: GoogleClient?
    @ObservationIgnored private let session: URLSession
    @ObservationIgnored private let signIn: AIKey
    @ObservationIgnored private let file: URL?
    @ObservationIgnored private let clock: @Sendable () -> Date
    @ObservationIgnored private let inFront: @MainActor () -> Bool
    @ObservationIgnored private var kept: Kept?
    @ObservationIgnored private var pass: GoogleCalendarAPI.Pass?
    @ObservationIgnored private var reading: Task<Void, Never>?
    @ObservationIgnored private var lastTry: Date?
    @ObservationIgnored private let settings: UserDefaults?
    /// Goes up with each Disconnect, so a sign-in that ends after it doesn't connect again.
    @ObservationIgnored private var disconnects = 0
    /// Set while a sign-in is meant to be here: the Keychain outlives a deleted app, this doesn't.
    private static let connectedKey = "google_calendar_connected"
    /// The longest a reading is waited for, so a slow network can't hold up the plan or a background launch.
    private let patience: Duration
    /// How a reading that got no answer is tried again.
    private let tries: ReadTries

    init(
        client: GoogleClient? = .inThisBuild, session: URLSession = AITransport.privateSession, signIn: AIKey = AIKey(account: "google_calendar"),
        file: URL? = URL.applicationSupportDirectory.appending(path: "google-events.json"), clock: @escaping @Sendable () -> Date = { Date() },
        inFront: @escaping @MainActor () -> Bool = { UIApplication.shared.applicationState != .background },
        settings: UserDefaults? = .standard, patience: Duration = .seconds(8),
        tries: ReadTries = ReadTries()
    ) {
        self.client = client
        self.session = session
        self.signIn = signIn
        self.file = file
        self.clock = clock
        self.inFront = inFront
        self.settings = settings
        self.patience = patience
        self.tries = tries
        // A sign-in left from an app that was deleted since isn't taken up again; `events` lets go of it.
        let isMeant = settings?.bool(forKey: Self.connectedKey) ?? true
        standing = client != nil && isMeant && signIn.load() != nil ? .on : .off
        if standing == .on { openKept() }
    }

    /// For tests and seeded launches: offered, never signed in, and nothing kept.
    static func throwaway() -> GoogleCalendar {
        GoogleCalendar(
            client: GoogleClient(id: "example.apps.googleusercontent.com"), signIn: AIKey(account: "no-google-\(UUID().uuidString)"), file: nil, settings: nil)
    }

    var isOffered: Bool { client != nil }
    /// Connected, or was until Google ended it: what was read last still counts.
    var isConnected: Bool { standing != .off }

    // MARK: Connecting

    /// Signs in on Google's own page, which `show` puts up and gives the answer of. True when the calendar can be read.
    @discardableResult
    func connect(show: (URL, _ scheme: String) async throws -> URL) async -> Bool {
        guard let client, !connecting, !ending else { return false }
        connecting = true
        problem = nil
        let round = disconnects
        defer { connecting = false }
        let question = GoogleSignIn(client: client)
        guard let page = question.page else { return false }
        let answer: URL
        do {
            answer = try await show(page, client.scheme)
        } catch {
            // Closing the page is an answer, not a problem.
            let isClosed = error is CancellationError || (error as? ASWebAuthenticationSessionError)?.code == .canceledLogin
            if !isClosed { problem = GoogleFailure.unreadable.words }
            return false
        }
        var api = GoogleCalendarAPI(client: client, session: session, tries: tries)
        let now = clock()
        var signedIn: String?
        do throws(GoogleFailure) {
            let pass = try await api.exchange(code: question.code(in: answer), verifier: question.verifier, now: now)
            signedIn = pass.refresh
            guard round == disconnects else { throw .signedOut }
            let today = Calendar.current.startOfDay(for: now)
            api.tries = tries.sharingBudget()
            let events = try await Self.read(api, access: pass.access, from: today, calendar: .current)
            guard round == disconnects else { throw .signedOut }
            guard let refresh = pass.refresh, signIn.save(refresh) else { throw .unreadable }
            settings?.set(true, forKey: Self.connectedKey)
            reading?.cancel()
            reading = nil
            self.pass = pass
            keep(Kept(events: events.events, from: today, readAt: now, account: events.account))
            standing = .on
            problem = nil
            return true
        } catch {
            // Disconnected meanwhile: that was the person's word, so there is nothing to say.
            if round == disconnects { problem = error.words }
            // Nothing is left signed in at Google for a connection that didn't come about.
            if let signedIn { _ = await api.end(signedIn) }
            return false
        }
    }

    /// Forgets the sign-in and what was read, at once. `endAtGoogle` then ends the sign-in there with what comes back.
    func disconnect() -> String? {
        let refresh = signIn.load()
        disconnects += 1
        settings?.removeObject(forKey: Self.connectedKey)
        reading?.cancel()
        reading = nil
        signIn.remove()
        forget()
        standing = .off
        problem = nil
        ending = refresh != nil && client != nil
        return refresh
    }

    /// Ends a sign-in at Google. Offline it can't be: the person is told where to do it.
    func endAtGoogle(_ refresh: String) async {
        guard let client else { return }
        let ended = await GoogleCalendarAPI(client: client, session: session, tries: tries).end(refresh)
        ending = false
        guard !ended else { return }
        problem = String(localized: "Disconnected here. I couldn’t tell Google: you can remove Evergreen in your Google Account, under Security.")
    }

    // MARK: Reading

    /// The events from `day` on. With the app in front an older reading is given at once and a new one follows behind the
    /// screen (`onChange`); otherwise, or with `fresh`, the new one is waited for, up to `patience`. When Google can't be reached, the last reading stands.
    func events(from day: Date, calendar: Calendar, fresh: Bool = false) async -> Events {
        if standing == .off, client != nil, let settings, signIn.load() != nil {
            if settings.bool(forKey: Self.connectedKey) {
                // A launch before the phone's first unlock couldn't read the Keychain yet.
                standing = .on
                openKept()
            } else if UIApplication.shared.isProtectedDataAvailable, !connecting {
                // Left from an app that was deleted since. On a locked phone the settings may not be readable, so then it waits.
                signIn.remove()
            }
        }
        // A launch with the phone locked couldn't read what was kept.
        if kept == nil, standing != .off { openKept() }
        guard standing == .on else { return kept?.events ?? Events() }
        let now = clock()
        let isFresh = kept.map { now.timeIntervalSince($0.readAt) < Self.fresh && $0.readAt <= now && $0.from <= day } ?? false
        let justTried = lastTry.map { now.timeIntervalSince($0) < Self.pause && $0 <= now } ?? false
        if fresh || (!isFresh && !(justTried && kept != nil)), reading == nil {
            lastTry = now
            reading = Task { [weak self] in await self?.readAgain(from: day, calendar: calendar) }
        }
        if let reading, fresh || kept == nil || !inFront() { await wait(for: reading) }
        return kept?.events ?? Events()
    }

    /// Waits for a reading, but no longer than `patience`; a late one still arrives through `onChange`.
    private func wait(for reading: Task<Void, Never>) async {
        let (ends, done) = AsyncStream.makeStream(of: Void.self)
        let one = Task {
            await reading.value
            done.finish()
        }
        let other = Task { [patience] in
            try? await Task.sleep(for: patience)
            done.finish()
        }
        for await _ in ends {}
        one.cancel()
        other.cancel()
    }

    private func readAgain(from day: Date, calendar: Calendar) async {
        defer { if !Task.isCancelled { reading = nil } }
        guard let client, let refresh = signIn.load() else { return }
        // One budget for the whole reading, however many calendars and pages it has.
        let api = GoogleCalendarAPI(client: client, session: session, tries: tries.sharingBudget())
        do throws(GoogleFailure) {
            let found: (events: Events, account: String?)
            do throws(GoogleFailure) {
                guard let access = try await access(api, refresh) else { return }
                found = try await Self.read(api, access: access, from: day, calendar: calendar)
            } catch .passEnded {
                // Google can end a pass early: a new one, once, before the sign-in is doubted.
                guard !Task.isCancelled else { return }
                pass = nil
                guard let access = try await access(api, refresh) else { return }
                found = try await Self.read(api, access: access, from: day, calendar: calendar)
            }
            // Disconnected, or connected anew, while it was being read.
            guard !Task.isCancelled else { return }
            let isNew = found.events != kept?.events
            keep(Kept(events: found.events, from: day, readAt: clock(), account: found.account))
            problem = nil
            if isNew, inFront() { onChange?() }
        } catch {
            guard !Task.isCancelled else { return }
            pass = nil
            // Only a sign-in taken back at Google is over. Any other refusal keeps it and is said; no network is no news.
            if error == .signedOut { standing = .ended } else if error != .unreachable { problem = error.words }
            Logger.model.error("Google Calendar couldn't be read: \(error.code, privacy: .public)")
        }
    }

    /// The pass in hand, or a new one when it ran out. Nil when the reading was called off meanwhile.
    private func access(_ api: GoogleCalendarAPI, _ refresh: String) async throws(GoogleFailure) -> String? {
        if let pass, pass.until > clock() { return pass.access }
        let renewed = try await api.renew(refresh, now: clock())
        guard !Task.isCancelled else { return nil }
        // Google may hand out a new lasting sign-in with it.
        if let next = renewed.refresh, next != refresh { signIn.save(next) }
        pass = renewed
        return renewed.access
    }

    private static func read(_ api: GoogleCalendarAPI, access: String, from day: Date, calendar: Calendar) async throws(GoogleFailure) -> (
        events: Events, account: String?
    ) {
        let end = calendar.date(byAdding: .day, value: window, to: day) ?? day
        let sources = try await api.sources(access: access)
        var found = Events()
        if sources.isCut { found.unreadFrom = day }
        for source in sources.items {
            let list = try await api.events(of: source, from: day, to: end, access: access)
            if list.isCut {
                // Events come by start, so everything before the last one read is known.
                let reached = list.items.last?.startDate(in: calendar) ?? day
                found.unreadFrom = min(found.unreadFrom ?? reached, max(reached, day))
            }
            for event in list.items {
                let read = event.reading(in: calendar)
                if let busy = read.busy { found.busy.append(busy) }
                if let placed = read.placed { found.placed.append(placed) }
            }
        }
        // An event shared between two of the person's calendars is there twice.
        found.busy = Busy.together(found.busy, [])
        found.placed = Busy.together(found.placed, [])
        return (found, sources.items.first(where: \.isPrimary)?.id)
    }

    // MARK: What is kept

    private func keep(_ new: Kept) {
        kept = new
        account = new.account
        guard let file else { return }
        _ = Logger.model.attempt("The Google events couldn't be kept") {
            try KeptFile.write(JSONEncoder().encode(new), to: file)
        }
    }

    private func openKept() {
        guard let file, KeptFile.exists(file), !KeptFile.isLocked(file) else { return }
        kept = Logger.model.attempt("The kept Google events couldn't be read; they are read again") {
            try JSONDecoder().decode(Kept.self, from: Data(contentsOf: file))
        }
        account = kept?.account
    }

    /// "Forget everything": the events read go, and are read again when they are needed. The sign-in stays.
    func forgetReading() {
        reading?.cancel()
        reading = nil
        forget()
    }

    private func forget() {
        kept = nil
        pass = nil
        account = nil
        lastTry = nil
        guard let file else { return }
        _ = Logger.model.attempt("The Google events couldn't be removed") { try KeptFile.remove(file) }
    }
}

extension Busy {
    /// Two calendars as one, in order of time. The same account can be on the iPhone's calendar and connected here: an
    /// event in both counts once, with the place one of them knows.
    static func together(_ one: [Busy], _ other: [Busy]) -> [Busy] {
        var seen: [ClosedRange<Date>: Int] = [:]
        var all: [Busy] = []
        for event in one + other where event.start <= event.end {
            if let index = seen[event.start...event.end], all[index].place == nil || event.place == nil || all[index].place == event.place {
                all[index].place = all[index].place ?? event.place
            } else {
                seen[event.start...event.end] = all.count
                all.append(event)
            }
        }
        return all.sorted { $0.start < $1.start }
    }
}
