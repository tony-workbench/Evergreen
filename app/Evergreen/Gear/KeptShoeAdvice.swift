import Foundation
import os

/// The search's answer for one pair of shoes, kept so the same pair isn't searched for twice.
struct KeptShoeAdvice: Codable, Equatable, Sendable {
    static let storeKey = "shoe-advice"

    /// The pair: the day it was started and its name.
    var pair: String
    var advice: ShoeAdvice

    static func pair(_ log: ShoeLog) -> String {
        "\(Int(log.startedOn.timeIntervalSince1970))|\(log.name ?? "")"
    }

    static func load(for log: ShoeLog, from defaults: UserDefaults) -> ShoeAdvice? {
        guard let data = defaults.data(forKey: storeKey),
            let kept = Logger.model.attempt(
                "The kept shoe advice couldn't be read; it is looked for again", { try JSONDecoder().decode(KeptShoeAdvice.self, from: data) }),
            kept.pair == pair(log)
        else { return nil }
        return kept.advice
    }

    static func save(_ advice: ShoeAdvice, for log: ShoeLog, to defaults: UserDefaults) {
        let kept = Logger.model.attempt("The shoe advice couldn't be kept") { try JSONEncoder().encode(KeptShoeAdvice(pair: pair(log), advice: advice)) }
        if let kept { defaults.set(kept, forKey: storeKey) }
    }
}
