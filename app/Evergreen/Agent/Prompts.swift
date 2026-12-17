/// Every prompt the app sends a model, in one list: what it is for, its version and the file it is written in. The version
/// is the day it was last changed; change it with the words, so a recorded eval says which words it measured.
///
/// The daily memory update's prompt is not here: it comes with the memory engine
/// (`memory-agent/src/agent/prompts.mjs`, which has a version of its own).
struct Prompt: Sendable {
    let name: String
    let version: String
    /// In `app/Evergreen/Agent`.
    let file: String
    /// The words that are the same in every request. What is about the person or the day comes after them.
    let text: String

    static let all = [
        Prompt(name: "router", version: Router.promptVersion, file: "Router.swift", text: Router.system),
        Prompt(name: "calendar", version: CalendarAgent.promptVersion, file: "Agents/CalendarAgent.swift", text: CalendarAgent.instructions),
        Prompt(name: "week plan", version: PlanAgent.promptVersion, file: "Agents/PlanAgent.swift", text: PlanAgent.system),
        Prompt(name: "movements", version: ContentAgent.promptVersion, file: "Agents/ContentAgent.swift", text: ContentAgent.system),
        Prompt(name: "plan questions", version: PlanTalk.promptVersion, file: "Agents/PlanTalk.swift", text: PlanTalk.system),
        Prompt(name: "memory questions", version: MemoryAgent.promptVersion, file: "Agents/MemoryAgent.swift", text: MemoryAgent.system),
        Prompt(name: "shoe search", version: ShoeSearch.promptVersion, file: "Agents/ShoeSearch.swift", text: ShoeSearch.system),
    ]

    /// Longer than this, in characters, and a prompt has grown into something no one reads any more.
    static let longest = 4000
}
