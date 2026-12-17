import Foundation
import Testing

@testable import Evergreen

/// The AI chooses each home day's movements and code checks them (plan 4.2): only movements open to the person,
/// problems sent back at most twice, and the rules' own content for any day that never passes.
struct ContentAgentTests {
    let engine = BundleContent(bundle: AppModel.planBundle)
    let days = [
        ContentAgent.Day(day: "2026-12-01", id: "home-2026-12-01", focus: "full"),
        ContentAgent.Day(day: "2026-12-03", id: "home-2026-12-03", focus: "full"),
    ]

    var rules: UserRules {
        var rules = UserRules()
        rules.isOn = true
        rules.equipment = []
        return rules
    }

    func rulesWeek() async throws -> [WorkoutContent] {
        try #require(await engine.week(days.map { (id: $0.id, focus: $0.focus) }, minutes: 30, basis: .init(rules: rules, log: WorkoutLog()))).contents
    }

    /// An answer giving each day the rules' own movements, in reverse order, with `reason`.
    func answer(_ week: [WorkoutContent], reason: String = "Legs first while you're fresh, then arms.", replacing: String? = nil) -> String {
        let days = week.map { content -> JSONValue in
            var items = content.items.reversed().map { ["movementId": .string($0.movementId.text), "sets": .number(Double($0.sets))] as JSONValue }
            if let replacing { items[safe: 0] = ["movementId": .string(replacing), "sets": 2] }
            return ["day": .string(String(content.sessionId!.text.dropFirst("home-".count))), "items": .array(items), "reason": .string(reason)]
        }
        return JSONValue.object(["days": .array(days)]).text
    }

    func agent(_ model: ScriptedModel) -> ContentAgent { ContentAgent(model: model, modelId: AIModels.standard, engine: engine) }

    func request(_ week: [WorkoutContent]) -> ContentAgent.Request {
        ContentAgent.Request(days: days, minutes: 30, rules: rules, log: WorkoutLog(), lighter: false, rulesWeek: week)
    }

    @Test func movementsTheAIChoseAreUsedOnceCodePassesThem() async throws {
        let week = try await rulesWeek()
        let model = ScriptedModel([ScriptedModel.text(answer(week))])
        let picked = try #require(await agent(model).pick(request(week)).picks)
        #expect(picked.keys.sorted() == days.map(\.day))
        let first = try #require(picked["2026-12-01"])
        #expect(first.content.items.map(\.movementId) == week[safe: 0]?.items.reversed().map(\.movementId))
        #expect(first.reason == "Legs first while you're fresh, then arms.")
        // What the AI is told: the movements open today and the limits, nothing about the person.
        let sent = await model.requests[safe: 0]?.messages[safe: 0]?["content"]?.string ?? ""
        #expect(sent.contains("Movements to choose from"))
        #expect(sent.contains("bodyweight_squat"))
        #expect(!sent.contains("backpack_row"), "no backpack: never offered")
    }

    @Test func aMovementThePersonDoesntHaveGoesBackAndIsFixed() async throws {
        let week = try await rulesWeek()
        let model = ScriptedModel([ScriptedModel.text(answer(week, replacing: "backpack_row")), ScriptedModel.text(answer(week))])
        let picked = try #require(await agent(model).pick(request(week)).picks)
        #expect(picked.count == 2)
        let requests = await model.requests
        #expect(requests.count == 2)
        let repair = requests[safe: 1]?.messages.last?["content"]?.string ?? ""
        #expect(repair.contains("The check found problems"))
    }

    @Test func aRepeatedOrAnUnaskedDayGoesBack() async throws {
        let week = try await rulesWeek()
        func changed(_ change: (inout [JSONValue]) -> Void) throws -> String {
            var days = try #require(JSONValue.parse(answer(week))?["days"]?.array)
            change(&days)
            return (["days": .array(days)] as JSONValue).text
        }
        let repeated = try changed { $0.append($0[0]) }
        let unasked = try changed { days in
            guard case .object(var extra) = days[safe: 0] else { return }
            extra["day"] = "2026-12-05"
            days.append(.object(extra))
        }
        for (wrong, said) in [(repeated, "2026-12-01 is there more than once"), (unasked, "2026-12-05 isn't one of the days asked for")] {
            let model = ScriptedModel([ScriptedModel.text(wrong), ScriptedModel.text(answer(week))])
            #expect(try #require(await agent(model).pick(request(week)).picks).count == 2)
            let requests = await model.requests
            #expect(requests.count == 2 && requests[safe: 1]?.messages.last?["content"]?.string?.contains(said) == true)
        }
    }

    @Test func anAnswerCutOffIsAskedForOnceMoreWithTwiceTheRoom() async throws {
        let week = try await rulesWeek()
        let model = ScriptedModel([ScriptedModel.text("{", stop: "max_tokens"), ScriptedModel.text(answer(week))])
        #expect(try #require(await agent(model).pick(request(week)).picks).count == 2)
        #expect(await model.requests.map(\.maxOutput) == [ContentAgent.maxOutput, ContentAgent.maxOutput * 2])
        // Cut off twice: no third try, and the rules' movements stand.
        let twice = ScriptedModel([ScriptedModel.text("{", stop: "max_tokens"), ScriptedModel.text("{", stop: "max_tokens"), ScriptedModel.text(answer(week))])
        #expect(await agent(twice).pick(request(week)) == .unanswered(.unreadable))
        #expect(await twice.requests.count == 2)
    }

    @Test func everyPictureTheLibraryNamesIsInTheApp() async throws {
        let library = await engine.library()
        let names = library.flatMap { $0.images ?? [] }
        #expect(!library.isEmpty && !names.isEmpty)
        await MainActor.run {
            for name in names { #expect(MovementPicture.load(name) != nil, "\(name)") }
        }
    }

    @Test func afterThreeWrongAnswersTheRulesContentStands() async throws {
        let week = try await rulesWeek()
        let wrong = ScriptedModel.text(answer(week, replacing: "not_a_movement"))
        let model = ScriptedModel([wrong, wrong, wrong])
        let picked = try #require(await agent(model).pick(request(week)).picks)
        #expect(picked.isEmpty)
        #expect(await model.requests.count == ContentAgent.maxRevisions + 1)
        // Each repair carries the question, the latest answer and what is wrong with it, and none before.
        #expect(await model.requests.map(\.messages.count) == [1, 3, 3])
    }

    @Test func aReasonThatCantBeShownIsNotShown() async throws {
        let week = try await rulesWeek()
        let bad = ScriptedModel.text(answer(week, reason: "Uses bodyweight_squat first."))
        let picked = try #require(await agent(ScriptedModel([bad, bad, bad])).pick(request(week)).picks)
        #expect(picked.isEmpty)
    }

    @Test func noAnswerIsNotKeptAsAnAnswer() async throws {
        let week = try await rulesWeek()
        let answer = await agent(ScriptedModel([.failure(.unreachable)])).pick(request(week))
        #expect(answer == .unanswered(.unreachable))
        #expect(answer.picks == nil && answer.isOffline, "offline: the week table says so, apart from a failure")
        let refused = await agent(ScriptedModel([.failure(.keyRefused)])).pick(request(week))
        #expect(refused == .unanswered(.keyRefused) && !refused.isOffline)
    }

    @Test func theDeadlineGoesWithEachRequestAndNothingIsAskedAfterIt() async throws {
        let week = try await rulesWeek()
        let later = ContinuousClock().now + .seconds(86_400)
        let model = ScriptedModel([ScriptedModel.text(answer(week))])
        var chooser = agent(model)
        chooser.deadline = later
        #expect(await chooser.pick(request(week)).picks?.count == days.count)
        #expect(await model.requests.map(\.deadline) == [later])
        chooser.deadline = ContinuousClock().now
        // Not offline, and not kept as an answer: it is asked again at the next chance.
        #expect(await chooser.pick(request(week)) == .unanswered(.unavailable))
        #expect(await model.requests.count == 1)
    }

    @Test func aChosenSessionIsDosedAgainFromTheLogAsItIsNow() async throws {
        let week = try await rulesWeek()
        let chosen = try #require(week.first)
        let session = BundleContent.Session(id: chosen.sessionId, focus: "full", minutes: 30)
        let again = try #require(
            await engine.propose(
                .init(proposal: ContentAgent.proposal(of: chosen), session: session),
                basis: .init(rules: rules, log: WorkoutLog())))
        #expect(again.pass)
        #expect(again.content?.items.map(\.movementId) == chosen.items.map(\.movementId))
    }
}
