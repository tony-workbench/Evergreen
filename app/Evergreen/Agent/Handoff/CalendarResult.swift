import Foundation

/// What the calendar engine answers: a preview, and sometimes one question.
struct CalendarResult: Codable, Equatable, Sendable {
    struct Question: Codable, Equatable, Sendable {
        struct Answer: Codable, Equatable, Sendable {
            var id: String
            var label: String
        }

        var text: String
        var answers: [Answer]
    }

    /// add, move, resize, cancel, race, question or none
    var kind: String
    var message: String
    var proposed: [PreviewBlock]
    var question: Question?
    var undoToken: OperationID?
    var replaces: JSONValue?
    /// The engine's own state, handed back on the next call.
    var state: JSONValue?
    /// The answer exactly as the engine gave it, handed back as `plan` when the person changes something.
    var raw: JSONValue?

    private enum CodingKeys: String, CodingKey { case kind, message, proposed, question, undoToken, replaces, state }

    /// Nothing else has to move and nothing is asked: it can be added with one tap.
    var isSimpleAdd: Bool { question == nil && !proposed.isEmpty && proposed.allSatisfy { $0.status == "new" } }
}

extension CalendarResult {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            kind: try values.word(.kind, from: ContractValues.ResultKind.self),
            message: try values.decode(String.self, forKey: .message),
            proposed: try values.decode([PreviewBlock].self, forKey: .proposed),
            question: try values.checkedIfPresent(.question, "too many answers") { (question: Question) in question.answers.count <= ContractValues.mostAnswers
            },
            undoToken: try values.decodeIfPresent(OperationID.self, forKey: .undoToken),
            replaces: try values.decodeIfPresent(JSONValue.self, forKey: .replaces),
            state: try values.decodeIfPresent(JSONValue.self, forKey: .state))
    }
}
