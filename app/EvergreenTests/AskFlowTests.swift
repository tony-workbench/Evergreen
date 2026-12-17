import Foundation
import Testing

@testable import Evergreen

/// One question at a time: a cancelled or replaced one changes nothing on screen, and a failed one keeps its sentence.
@MainActor
struct AskFlowTests {
    private func ask(_ model: AppModel, _ sentence: String, gate: GatedModel) async -> Task<Void, Never> {
        let asking = Task { await model.askEvergreen(sentence) }
        await gate.waitUntilAsked()
        return asking
    }

    @Test(arguments: ["Add a 30 minute walk tomorrow evening", "Plan my week", "What do you remember about me?"])
    func aCancelledQuestionNeverPutsACardUp(sentence: String) async throws {
        for route in ["calendar", "week", "memory"] {
            let model = try AppRig().model
            let gate = GatedModel([ScriptedModel.text(#"{"agent":"\#(route)"}"#)])
            model.scriptedModel = gate
            let asking = await ask(model, sentence, gate: gate)
            asking.cancel()
            model.dismissAsk()
            await gate.open()
            await asking.value
            #expect(model.ask == .idle && model.placement == nil && model.pendingMemory == nil && model.unanswered == nil, "\(route)")
        }
    }

    /// Cancelled one step later, while the agent the sentence went to is answering.
    @Test(arguments: [
        ("Add a 30 minute walk tomorrow evening", "calendar", #"{"kind":"add","activity":"walk","minutes":30,"more":false}"#),
        ("Why this week?", "plan", "Your usual Sunday run."), ("What do you remember about me?", "memory", "You run on Sundays."),
    ])
    func aQuestionCancelledWhileItsAgentAnswersPutsNoCardUp(sentence: String, route: String, answer: String) async throws {
        let model = try AppRig().model
        _ = try? await model.loadWeekPlan()
        let gate = GatedModel([ScriptedModel.text(#"{"agent":"\#(route)"}"#), ScriptedModel.text(answer)], free: 1)
        model.scriptedModel = gate
        let asking = await ask(model, sentence, gate: gate)
        asking.cancel()
        model.dismissAsk()
        await gate.open()
        await asking.value
        #expect(model.ask == .idle && model.placement == nil && model.unanswered == nil)
    }

    @Test func aCancelledQuestionThatFailsSaysNothing() async throws {
        let model = try AppRig().model
        let gate = GatedModel([.failure(.keyRefused)])
        model.scriptedModel = gate
        let asking = await ask(model, "Why this week?", gate: gate)
        asking.cancel()
        model.dismissAsk()
        await gate.open()
        await asking.value
        #expect(model.ask == .idle && model.unanswered == nil)
    }

    @Test func aSecondQuestionReplacesTheFirst() async throws {
        let rig = try AppRig()
        let model = rig.model
        let gate = GatedModel([ScriptedModel.text(#"{"agent":"none"}"#)])
        model.scriptedModel = gate
        model.asking.ask("Add a walk tomorrow")
        await gate.waitUntilAsked()
        model.scriptedModel = ScriptedModel([ScriptedModel.text(#"{"agent":"none"}"#)])
        model.asking.ask("What's the weather on Mars?")
        try await rig.wait("the second answer") { if case .answer = model.ask { true } else { false } }
        let shown = model.ask
        await gate.open()
        for _ in 0..<50 { await Task.yield() }
        #expect(model.ask == shown && model.placement == nil)
    }

    @Test func aSentenceThatIsTooLongIsKeptAndNotSent() async throws {
        let model = try AppRig().model
        let scripted = ScriptedModel([ScriptedModel.text(#"{"agent":"none"}"#)])
        model.scriptedModel = scripted
        let long = String(repeating: "a", count: AskEvergreen.longestSentence + 1)
        await model.askEvergreen(long)
        guard case .problem(let said) = model.ask else {
            Issue.record("it was taken: \(model.ask)")
            return
        }
        #expect(said.contains("too long") && model.unanswered?.sentence == long)
        #expect(await scripted.requests.isEmpty)
        // The longest one allowed is asked, and clears what was kept.
        await model.askEvergreen(String(long.dropLast()))
        #expect(await scripted.requests.count == 1 && model.unanswered == nil)
    }

    /// Asked again and failed in the same way: the field takes the sentence back the second time too.
    @Test func aSentenceThatFailsTwiceComesBackTwice() async throws {
        let model = try AppRig().model
        model.scriptedModel = ScriptedModel([.failure(.keyRefused), .failure(.keyRefused)])
        await model.askEvergreen("Move my run")
        let first = try #require(model.unanswered)
        await model.askEvergreen("Move my run")
        let second = try #require(model.unanswered)
        #expect(first.sentence == "Move my run" && second.sentence == first.sentence && second != first)
    }

    @Test func notToCancelIsAnsweredAndNothingIsPreviewed() async throws {
        let rig = try AppRig()
        try rig.plan(.run, id: "the-run", day: 1, hour: 7)
        // The rig's model can't be reached, so the sentence is read by code.
        await rig.model.askEvergreen("Don't cancel tomorrow's run")
        guard case .answer(agent: .calendar, let said) = rig.model.ask else {
            Issue.record("no answer: \(rig.model.ask)")
            return
        }
        #expect(said.contains("left it as it is") && rig.model.placement == nil && rig.model.plan.map(\.id) == ["the-run"])
    }

    /// The service is switched while the first one still answers: that answer is shown as an answer to its question, and
    /// nothing of it, model or key, ends up with the new service.
    @Test func anAnswerArrivingAfterTheServiceWasSwitchedChangesNoConnection() async throws {
        let model = try AppRig().model
        let gate = GatedModel([ScriptedModel.text(#"{"agent":"none"}"#)])
        model.scriptedModel = gate
        let asking = await ask(model, "What's the weather on Mars?", gate: gate)
        let other = ScriptedModel([])
        model.scriptedModel = other
        model.aiConnection = AIConnection(service: .fal, model: "openai/gpt-5-mini")
        await gate.open()
        await asking.value
        guard case .answer = model.ask else {
            Issue.record("no answer: \(model.ask)")
            return
        }
        #expect(model.aiConnection.service == .fal)
        #expect(await other.requests.isEmpty)
    }
}
