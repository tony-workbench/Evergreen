import Foundation
import Testing

@testable import Evergreen

/// The words sent to the models: how long they are, what comes first, and that the list of them is complete.
struct PromptTests {
    @Test func noPromptIsEmptyOrTooLongAndEachHasItsOwnNameAndVersion() {
        for prompt in Prompt.all {
            #expect(!prompt.text.isEmpty && prompt.text.count <= Prompt.longest, "\(prompt.name): \(prompt.text.count) characters")
            #expect(prompt.version.wholeMatch(of: /\d{4}-\d{2}-\d{2}\.\d+/) != nil, "\(prompt.name)")
        }
        #expect(Set(Prompt.all.map(\.name)).count == Prompt.all.count)
    }

    @Test(.needsAppSources) func everyFileWithAPromptIsInTheList() throws {
        let agent = UserFacingWordsTests.app.appending(path: "Agent")
        for prompt in Prompt.all {
            #expect(FileManager.default.fileExists(atPath: agent.appending(path: prompt.file).path), "\(prompt.file)")
        }
        let all = try #require(FileManager.default.enumerator(at: agent, includingPropertiesForKeys: nil))
        for case let file as URL in all where file.pathExtension == "swift" {
            guard try String(contentsOf: file, encoding: .utf8).contains("static let promptVersion") else { continue }
            #expect(Prompt.all.contains { $0.file.hasSuffix(file.lastPathComponent) }, "\(file.lastPathComponent)")
        }
    }

    /// A service that keeps a repeated beginning can only reuse it when nothing that changes comes before it.
    @Test func whatNeverChangesComesFirst() async throws {
        func calendar(_ now: String, _ planned: [(id: PlanEntryID, activity: ActivityKind, start: LocalTime, minutes: Int)]) throws -> CalendarAgent {
            CalendarAgent(model: ScriptedModel([]), modelId: AIModels.standard, schema: [:], now: try #require(LocalTime(now)), planned: planned)
        }
        let one = try calendar("2026-11-23T09:00:00-08:00", [])
        let other = try calendar("2026-12-03T10:00:00-08:00", [("w", .run, #require(LocalTime("2026-12-04T07:00:00-08:00")), 40)])
        #expect(one.system.hasPrefix(CalendarAgent.instructions) && other.system.hasPrefix(CalendarAgent.instructions) && one.system != other.system)
        #expect(!CalendarAgent.instructions.contains("2026-"))

        // Every other prompt is sent as it is; what is about the person is in the message after it.
        let router = ScriptedModel([ScriptedModel.text(#"{"agent":"plan"}"#)])
        let plan = ScriptedModel([PlanFakes.answer([])])
        _ = try await Router(model: router, modelId: AIModels.standard).route("Why Sunday?")
        _ = await PlanFakes.agent(plan).week()
        #expect(await router.requests.first?.system == Router.system)
        #expect(await plan.requests.first?.system == PlanAgent.system)
    }
}
