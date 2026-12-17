import Foundation
import Testing

@testable import Evergreen

/// What a sentence takes back or rules out: "don't cancel the run" cancels nothing, and "any day but Friday" never lands on Friday.
struct RuledOutTests {
    static let today = "2026-11-23"  // a Monday
    static let friday = "2026-11-27"

    static func agent(_ model: ScriptedModel) async -> CalendarAgent {
        CalendarAgent(
            model: model, modelId: AIModels.standard, schema: await AppModel.calendarBundle.call("calendarIntentSchema"),
            now: LocalTime("2026-11-23T09:00:00-08:00")!, planned: [("w-run", .run, LocalTime("2026-11-24T07:00:00-08:00")!, 40)])
    }

    @Test(arguments: [
        "don't cancel tomorrow's run", "Don’t cancel the run", "please do not move my run", "never skip the run tomorrow",
        "I'd rather not cancel tomorrow's run",
    ])
    func aVerbTakenBackAsksForNothing(sentence: String) async {
        #expect(CalendarAgent.asked(in: SentenceFacts.said(sentence)) == (false, false, true))
        // No model: code makes no change of it. A model that reads it as a cancel anyway is sent back.
        let down = await Self.agent(ScriptedModel([.failure(.unreachable)]))
        #expect(down.codeIntent(sentence) == nil)
        #expect(await down.intent(for: sentence).intent == nil)
        #expect(down.read(#"{"kind":"cancel","targetWorkoutId":"w-run"}"#, sentence: sentence).0 == nil)
    }

    @Test(arguments: ["cancel tomorrow's run", "not doing the run tomorrow", "i can't do the run tomorrow, take it off"])
    func aPlainCancelStillIsOne(sentence: String) async {
        #expect(await Self.agent(ScriptedModel([])).codeIntent(sentence) == CalendarIntent(kind: "cancel", targetWorkoutId: "w-run"))
    }

    @Test(arguments: [
        ("add a run any day but friday", [friday]), ("yoga this week, not on friday", [friday]),
        ("add a walk any day except friday or saturday", [friday, "2026-11-28"]),
    ])
    func aDayRuledOutIsNeverTheDayAskedFor(sentence: String, days: [String]) {
        let facts = SentenceFacts(sentence, today: Self.today)
        #expect(facts.day == nil && facts.notDays == days)
        #expect(facts.filling(CalendarIntent(kind: "add", activity: .run)).notDays == days)
        // A cancel has no use for it.
        #expect(facts.filling(CalendarIntent(kind: "cancel", targetWorkoutId: "w")).notDays == nil)
    }

    @Test func aDayAskedForBesideOneRuledOutIsKept() {
        let facts = SentenceFacts("add a run on wednesday, not friday", today: Self.today)
        #expect(facts.day == "2026-11-25" && facts.notDays == [Self.friday])
        #expect(SentenceFacts("add a run on friday", today: Self.today).notDays == nil)
    }

    @Test func aModelThatPicksTheRuledOutDayIsSentBack() async throws {
        let model = ScriptedModel([
            ScriptedModel.text(#"{"kind":"add","activity":"run","day":"2026-11-27","notDays":["2026-11-27"],"more":false}"#),
            ScriptedModel.text(#"{"kind":"add","activity":"run","day":"","notDays":["2026-11-27"],"more":false}"#),
        ])
        let agent = await Self.agent(model)
        let read = await agent.intent(for: "add a run any day but friday")
        #expect(read.intent == CalendarIntent(kind: "add", activity: .run, notDays: [Self.friday]) && read.source == .model(repairs: 1))
        #expect(await model.requests[safe: 1]?.messages.last?["content"]?.string?.contains("is also in notDays") == true)
        #expect(agent.dateProblem(CalendarIntent(kind: "add", activity: .run, notDays: ["2026-12-25"])) != nil)
    }
}
