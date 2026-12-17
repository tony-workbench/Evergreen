import CryptoKit
import Foundation

/// The app's own registration with Google, which its sign-in page is opened for. The id isn't a secret: it says which app
/// is asking, and Google sends the answer only to that app's own address. It comes from the build setting GOOGLE_CLIENT_ID
/// (app/README.md, "Google Calendar"); a build without one doesn't offer Google Calendar.
struct GoogleClient: Equatable, Sendable {
    let id: String

    private static let suffix = ".apps.googleusercontent.com"

    /// Nil for anything that isn't an iOS client id.
    init?(id: String) {
        let id = id.trimmingCharacters(in: .whitespaces)
        guard id.hasSuffix(Self.suffix), id.count > Self.suffix.count else { return nil }
        self.id = id
    }

    static var inThisBuild: GoogleClient? {
        (Bundle.main.object(forInfoDictionaryKey: "GoogleClientID") as? String).flatMap(GoogleClient.init(id:))
    }

    /// The address Google answers to: the client id turned round, which only this app's sign-in sheet listens for.
    var scheme: String { "com.googleusercontent.apps." + id.dropLast(Self.suffix.count) }
    var redirect: String { scheme + ":/oauth2redirect" }
}

/// One sign-in on Google's own page, in the system's sign-in sheet: the app never sees the password. The random
/// `verifier` stays here until the code is exchanged, so a code read by anyone else is worth nothing (PKCE), and `state`
/// ties the answer to this question.
struct GoogleSignIn: Sendable {
    /// Reading calendars and their events; nothing can be changed with it.
    static let scope = "https://www.googleapis.com/auth/calendar.readonly"
    /// 32 random bytes are the 43 characters PKCE asks for at least.
    private static let randomBytes = 32

    let client: GoogleClient
    let verifier = Self.random()
    let state = Self.random()

    /// Google's sign-in page for this app.
    var page: URL? {
        var parts = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")
        let challenge = Self.urlSafe(Data(SHA256.hash(data: Data(verifier.utf8))))
        parts?.queryItems = [
            URLQueryItem(name: "client_id", value: client.id), URLQueryItem(name: "redirect_uri", value: client.redirect),
            URLQueryItem(name: "response_type", value: "code"), URLQueryItem(name: "scope", value: Self.scope),
            URLQueryItem(name: "code_challenge", value: challenge), URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: state),
        ]
        return parts?.url
    }

    /// The one-time code in Google's answer. An answer to another question, or none at all, is refused.
    func code(in answer: URL) throws(GoogleFailure) -> String {
        let items = URLComponents(url: answer, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard answer.scheme?.lowercased() == client.scheme.lowercased(), value("state") == state else { throw .unreadable }
        if value("error") != nil { throw .notAllowed }
        guard let code = value("code"), !code.isEmpty else { throw .unreadable }
        return code
    }

    private static func random() -> String {
        var generator = SystemRandomNumberGenerator()
        return urlSafe(Data((0..<randomBytes).map { _ in UInt8.random(in: .min ... .max, using: &generator) }))
    }

    private static func urlSafe(_ data: Data) -> String {
        data.base64EncodedString().replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
    }
}

/// Why Google Calendar couldn't be read.
enum GoogleFailure: Error, Equatable {
    /// The person said no on Google's page, or left the calendar out of what they allowed.
    case notAllowed
    /// The sign-in is over: taken back in the Google account, or too old.
    case signedOut
    /// Google no longer takes the short-lived pass; the sign-in itself may still be good.
    case passEnded
    /// No answer, or a passing trouble at Google.
    case unreachable
    /// An answer that makes no sense.
    case unreadable

    var words: String {
        switch self {
        case .notAllowed: "Google didn’t let me see your calendar. Connect again and allow it to keep workouts clear of your events."
        case .signedOut, .passEnded: "Your Google sign-in ended. Connect again to keep workouts clear of your events."
        case .unreachable: "I couldn’t reach Google. Check your connection and try again."
        case .unreadable: "Google’s answer didn’t make sense to me. Try again."
        }
    }
}
