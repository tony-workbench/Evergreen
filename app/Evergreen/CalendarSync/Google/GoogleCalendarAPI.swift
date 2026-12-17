import Foundation

/// The requests to Google: the sign-in's exchange, refresh and end, and reading the events. Of an event only its times,
/// place, kind and the person's own answer to it are asked for; titles, other guests and notes are never sent to the
/// phone. Of a calendar, its id and name, to leave Evergreen's own and the holidays out.
struct GoogleCalendarAPI: Sendable {
    /// A short-lived pass to read the calendar, and, from a sign-in, the lasting one it can be renewed with.
    struct Pass: Equatable, Sendable {
        var access: String
        var until: Date
        var refresh: String?
    }

    /// One calendar of the account.
    struct Source: Equatable, Sendable {
        var id: String
        var isPrimary: Bool
    }

    let client: GoogleClient
    var session: URLSession = AITransport.privateSession

    private static let token = "https://oauth2.googleapis.com/token"
    private static let calendars = "https://www.googleapis.com/calendar/v3"
    private static let timeout: TimeInterval = 15
    /// A pass is renewed this long before it ends, so it doesn't run out on the way.
    private static let margin: TimeInterval = 60
    /// More pages than anyone's three weeks fill; a stop for an answer that never ends.
    private static let mostPages = 10

    // MARK: Signing in

    func exchange(code: String, verifier: String, now: Date) async throws(GoogleFailure) -> Pass {
        let answer = try await ask(for: ["grant_type": "authorization_code", "code": code, "code_verifier": verifier, "redirect_uri": client.redirect])
        // The person can leave the calendar out on Google's page.
        guard answer["scope"]?.string?.split(separator: " ").contains(Substring(GoogleSignIn.scope)) == true else { throw .notAllowed }
        let pass = try pass(in: answer, now: now)
        guard pass.refresh != nil else { throw .unreadable }
        return pass
    }

    func renew(_ refresh: String, now: Date) async throws(GoogleFailure) -> Pass {
        try pass(in: await ask(for: ["grant_type": "refresh_token", "refresh_token": refresh]), now: now)
    }

    /// Ends the sign-in at Google too. False when Google couldn't be told.
    func end(_ refresh: String) async -> Bool {
        guard let url = URL(string: "https://oauth2.googleapis.com/revoke") else { return false }
        // A 400 means it had ended already.
        return (try? await answer(to: form(url, ["token": refresh]))).map { [200, 400].contains($0.1) } ?? false
    }

    private func ask(for fields: [String: String]) async throws(GoogleFailure) -> JSONValue {
        guard let url = URL(string: Self.token) else { throw .unreadable }
        let (answer, status) = try await answer(to: form(url, fields.merging(["client_id": client.id]) { $1 }))
        guard status == 200 else {
            throw answer?["error"]?.string == "invalid_grant" ? .signedOut : Self.failure(status)
        }
        guard let answer else { throw .unreadable }
        return answer
    }

    private func pass(in answer: JSONValue, now: Date) throws(GoogleFailure) -> Pass {
        guard let access = answer["access_token"]?.string, let seconds = answer["expires_in"]?.number else { throw .unreadable }
        return Pass(access: access, until: now.addingTimeInterval(seconds - Self.margin), refresh: answer["refresh_token"]?.string)
    }

    // MARK: Reading

    /// The calendars the person keeps ticked in Google Calendar, without holidays, birthdays and Evergreen's own.
    func sources(access: String) async throws(GoogleFailure) -> [Source] {
        let items = try await pages("/users/me/calendarList", ["fields": "nextPageToken,items(id,summary,primary,selected)"], access: access)
        return items.compactMap { item in
            guard let id = item["id"]?.string, item["summary"]?.string != CalendarSync.calendarTitle,
                  !id.hasSuffix("#holiday@group.v.calendar.google.com"), !id.hasSuffix("#contacts@group.v.calendar.google.com") else { return nil }
            let isPrimary = item["primary"]?.bool == true
            return isPrimary || item["selected"]?.bool == true ? Source(id: id, isPrimary: isPrimary) : nil
        }
    }

    /// The events of one calendar between two moments, repeating ones told out. A calendar that is gone or closed holds none.
    func events(of source: Source, from start: Date, to end: Date, access: String) async throws(GoogleFailure) -> [GoogleEvent] {
        guard let id = source.id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return [] }
        do {
            let items = try await pages("/calendars/\(id)/events", [
                "singleEvents": "true", "maxResults": "2500", "maxAttendees": "1",
                "timeMin": start.formatted(.iso8601), "timeMax": end.formatted(.iso8601),
                "fields": "nextPageToken,items(start,end,status,transparency,eventType,location,attendees(self,responseStatus))",
            ], access: access)
            return items.map(GoogleEvent.init)
        } catch .notAllowed where !source.isPrimary {
            return []
        }
    }

    private func pages(_ path: String, _ query: [String: String], access: String) async throws(GoogleFailure) -> [JSONValue] {
        var items: [JSONValue] = [], next: String?
        for _ in 0..<Self.mostPages {
            var parts = URLComponents(string: Self.calendars + path)
            var all = query
            all["pageToken"] = next
            parts?.percentEncodedQuery = Self.encoded(all)
            guard let url = parts?.url else { throw .unreadable }
            var request = URLRequest(url: url, timeoutInterval: Self.timeout)
            request.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
            let (answer, status) = try await answer(to: request)
            guard status == 200 else { throw Self.failure(status, reason: answer?["error"]?["errors"]?.array?.first?["reason"]?.string) }
            guard let answer else { throw .unreadable }
            items += answer["items"]?.array ?? []
            next = answer["nextPageToken"]?.string
            if next == nil { break }
        }
        return items
    }

    // MARK: The wire

    private func form(_ url: URL, _ fields: [String: String]) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: Self.timeout)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(Self.encoded(fields).utf8)
        return request
    }

    /// Letters, digits and the four marks no server reads as anything else.
    private static let plain = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    private static func encoded(_ fields: [String: String]) -> String {
        fields.sorted { $0.key < $1.key }
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: plain) ?? "")" }
            .joined(separator: "&")
    }

    private func answer(to request: URLRequest) async throws(GoogleFailure) -> (JSONValue?, Int) {
        do {
            let (data, response) = try await session.data(for: request, delegate: AITransport.StaysPut())
            return (try? JSONDecoder().decode(JSONValue.self, from: data), (response as? HTTPURLResponse)?.statusCode ?? 0)
        } catch {
            throw .unreachable
        }
    }

    private static func failure(_ status: Int, reason: String? = nil) -> GoogleFailure {
        switch status {
        // Too many requests also comes as a 403, and passes.
        case 403 where reason?.localizedCaseInsensitiveContains("limit") == true: .unreachable
        case 401: .passEnded
        case 403, 404, 410: .notAllowed
        case 429, 500...: .unreachable
        default: .unreadable
        }
    }
}

/// One event as Google gives it: only what says when the person is busy and where.
struct GoogleEvent: Equatable, Sendable {
    var start: JSONValue?
    var end: JSONValue?
    var place: String?
    var isFree = false
    /// Cancelled, turned down, or no event at all (a birthday, "working from home").
    var isNothing = false

    init(_ item: JSONValue) {
        start = item["start"]
        end = item["end"]
        place = item["location"]?.string?.trimmingCharacters(in: .whitespacesAndNewlines)
        isFree = item["transparency"]?.string == "transparent"
        let mine = item["attendees"]?.array?.first { $0["self"]?.bool == true }
        isNothing = item["status"]?.string == "cancelled" || mine?["responseStatus"]?.string == "declined"
            || ["birthday", "workingLocation"].contains(item["eventType"]?.string)
    }

    /// The event as the app reads any calendar: timed ones that take up time are busy, the others count only for their place.
    func reading(in calendar: Calendar) -> (busy: Busy?, placed: Busy?) {
        guard !isNothing, let from = Self.moment(start, in: calendar), let to = Self.moment(end, in: calendar) else { return (nil, nil) }
        let place = place.flatMap { $0.isEmpty ? nil : EventPlace.text($0) }
        let event = Busy(start: from.date, end: to.date, place: place)
        if !from.isDay, !isFree { return (event, nil) }
        return (nil, place == nil ? nil : event)
    }

    /// A time, or the midnight a whole day starts at here.
    private static func moment(_ value: JSONValue?, in calendar: Calendar) -> (date: Date, isDay: Bool)? {
        if let text = value?["dateTime"]?.string { return (try? Date(text, strategy: .iso8601)).map { ($0, false) } }
        let parts = value?["date"]?.string?.split(separator: "-").compactMap { Int($0) } ?? []
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])).map { ($0, true) }
    }
}
