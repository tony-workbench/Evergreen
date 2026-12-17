import Foundation

/// Whose week a model shows: the person's own, from Apple Health, or the
/// fixed week a throwaway model starts from.
enum PersonaKey: String {
    case me
    case tour

    /// Read from Apple Health.
    var isReal: Bool { self == .me }
}
