import Foundation

/// Words the person typed or that came from Apple Health (a shoe's name, a
/// workout's label, a goal), made safe to put in front of the model: one
/// line, short, and without the marks that could close a quote or a block.
/// The model is told such text is a name and nothing more.
enum QuotedData {
    static let longest = 40

    /// Whether a "name" is really an address or an id: an email, a web address, a phone number or a long code. Such a text is
    /// about the person or an account, not about a thing, so it isn't sent to a web search.
    static func looksPrivate(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.contains("@") || lower.contains("://") || lower.contains("www.")
            || lower.contains(/[a-z0-9-]\.(?:com|net|org|io|co|app|dev|me|edu|gov)\b/)
            // Seven digits or more in one run, spaces and dashes allowed: a phone or an order number. No shoe has that.
            || lower.contains(/\d(?:[ -]?\d){6,}/)
            // Hexadecimal of an id's length with both letters and digits in it.
            || lower.matches(of: /[0-9a-f-]{16,}/).contains { $0.output.contains(where: \.isNumber) }
    }

    static func name(_ text: String) -> String {
        let kept = text.unicodeScalars.map { scalar -> Character in
            if CharacterSet.controlCharacters.contains(scalar) || CharacterSet.newlines.contains(scalar) { return " " }
            return "\"`{}<>|\\".unicodeScalars.contains(scalar) ? " " : Character(scalar)
        }
        let words = String(kept).split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
        return String(words.prefix(longest)).trimmingCharacters(in: .whitespaces)
    }
}
