import Foundation

/// The Gemini model Evergreen starts with. One model does every step (sorting
/// a sentence, the calendar, the plan, the daily memory update, shoes); the
/// person can pick any other in Settings (`AIConnection`).
enum AIModels {
    static let standard = "gemini-3.8-flash"
    static let settingKey = "ai_model"
}
