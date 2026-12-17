import Foundation
import Observation

/// "Ask Evergreen": one sentence in, one card out. A small router picks the
/// agent; the agent works with its tools; the answer shows on the card at the
/// top of Today. Everything here needs the person's own AI key, which is
/// connected, checked and removed here too.
@Observable
@MainActor
final class AskEvergreen {
    /// "What do you remember about me?" is answered with this many remembered lines at most.
    static let rememberedLines = 3
    /// The app model this is part of: the clock, the plan, the engines and the other parts are read from it.
    @ObservationIgnored unowned let app: AppModel
    /// The last four characters of the connected AI key ("…a1b2"); nil when none is connected.
    var aiKeyTail: String?
    /// Where Gemini's key is kept; the other services' are kept beside it, each under its own name (`AIConnection.keyAccount`).
    @ObservationIgnored let aiKeyStore: AIKey
    /// The service in use, and its model.
    var connection: AIConnection
    /// A key given for this run only, through the environment of a debug build: never stored, logged or shown.
    @ObservationIgnored var sessionKey: String?
    /// The models the connected key can use, from the last check.
    var aiModels: [String] = []
    @ObservationIgnored private var connectionCheck: UUID?
    /// A model that answers from a script instead of the API (tests and debug screenshots).
    @ObservationIgnored var scriptedModel: (any LanguageModel)?
    /// The network session the AI is reached through (tests give a fake one).
    @ObservationIgnored var aiSession: URLSession = AITransport.privateSession
    /// Where "Ask Evergreen" stands.
    var ask = AskState.idle
    /// The question in flight, so it can be cancelled.
    @ObservationIgnored var askTask: Task<Void, Never>?
    /// A memory change the person asked for, waiting for their confirmation.
    var pendingMemory: PendingMemory?
    /// "One day" on the forget question: Today opens What I remember, where the days are.
    var memorySheetAsked = false
    /// "Ask Evergreen" answers from the engines' own rules instead of a model (debug screens and tests).
    @ObservationIgnored var askWithoutModel = false

    init(app: AppModel, key: AIKey) {
        self.app = app
        aiKeyStore = key
        connection = .load(from: app.settings)
        aiKeyTail = app.onDevice ? savedTail(for: connection) : nil
    }

    /// Whether an AI key is connected.
    var aiConnected: Bool { aiKeyTail != nil }

    /// The model every step asks, at the service in use.
    var modelId: String { connection.model }

    /// "Check connection & save": asks the service whether this key and model
    /// work, and only then saves the key in the Keychain and switches to that
    /// service. Nil when connected; otherwise one plain sentence on what went
    /// wrong, never with the key in it. An empty key checks the one already
    /// saved for that service. Without `chosen`, the connection in use is checked.
    func connectAI(key: String, to chosen: AIConnection? = nil) async -> String? {
        let typed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        var chosen = chosen ?? connection
        chosen.model = chosen.model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard chosen.base != nil else { return "The address has to start with https:// and name a server." }
        guard chosen.modelIsValid else { return chosen.model.isEmpty ? "Choose a model first." : "That isn’t a model’s name. Choose one from the list." }
        guard let key = typed.isEmpty ? savedKey(for: chosen) : typed else { return "Paste your key first." }
        let check = UUID()
        connectionCheck = check
        defer { if connectionCheck == check { connectionCheck = nil } }
        let models: [String]
        do {
            models = try await Self.check(chosen, key: key, session: aiSession)
        } catch {
            guard connectionCheck == check, !Task.isCancelled else { return "Check cancelled." }
            return AppModel.keyProblem(error, with: chosen)
        }
        // A disconnect or a newer check while the network was busy supersedes this reply.
        guard connectionCheck == check, !Task.isCancelled else { return "Check cancelled." }
        if !typed.isEmpty {
            guard store(for: chosen).save(key) else { return "That didn’t save. Try again." }
        }
        let switched = !Self.sameKey(chosen, connection)
        if chosen != connection {
            connection = chosen
            chosen.save(to: app.settings)
        }
        if !typed.isEmpty || switched { aiKeyTail = savedTail(for: chosen) }
        aiModels = models
        app.log("AI connected: \(chosen.name)")
        return nil
    }

    /// Whether the key and model work, and the models there are. Gemini's list needs the key, so a model on it is check
    /// enough; a model that isn't, and every model elsewhere (the list may be public or missing), is asked one tiny question.
    private static func check(_ chosen: AIConnection, key: String, session: URLSession) async throws(ModelFailure) -> [String] {
        if chosen.service == .gemini {
            let models = try await GeminiClient.models(key: key, session: session)
            if !models.contains(chosen.model) { try await ask(chosen, key: key, session: session) }
            return models
        }
        try await ask(chosen, key: key, session: session)
        do {
            return try await ChatClient.models(chosen, key: key, session: session)
        } catch {
            // It answered, so it works; not every service has a list.
            return []
        }
    }

    /// One tiny question, so a wrong key or a wrong model shows when connecting and not in the middle of a plan.
    private static func ask(_ chosen: AIConnection, key: String, session: URLSession) async throws(ModelFailure) {
        _ = try await chosen.client(key: key, session: session, usage: nil).reply(to: ModelRequest(
            model: chosen.model, system: "", messages: [["role": "user", "content": "Reply with OK."]], timeout: AITransport.listTimeout, effort: "low"))
    }

    /// The models to choose from at a service: its own list, or nil when it can't be read. The key goes to that service only.
    func models(for chosen: AIConnection, typedKey: String) async -> [String]? {
        let typed = typedKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = typed.isEmpty ? savedKey(for: chosen) ?? "" : typed
        do {
            return chosen.service == .gemini ? try await GeminiClient.models(key: key, session: aiSession)
                : try await ChatClient.models(chosen, key: key, session: aiSession)
        } catch {
            return nil
        }
    }

    /// Removes the key of the service in use from this phone.
    func disconnectAI() {
        connectionCheck = nil
        cancelAsk()
        store(for: connection).remove()
        aiKeyTail = savedTail(for: connection)
        aiModels = []
    }

    /// Removes the key saved for a service, whether or not it is the one in use.
    func removeKey(for chosen: AIConnection) {
        // A check still running for it must not save it again.
        connectionCheck = nil
        if Self.sameKey(chosen, connection) { disconnectAI() } else { store(for: chosen).remove() }
    }

    private static func sameKey(_ a: AIConnection, _ b: AIConnection) -> Bool { a.keyAccount("") == b.keyAccount("") }

    /// Where a connection's key is kept: each service has its own place, so a key is never sent to another.
    private func store(for chosen: AIConnection) -> AIKey { AIKey(account: chosen.keyAccount(aiKeyStore.account)) }

    private func savedKey(for chosen: AIConnection) -> String? {
        chosen.service == .gemini && sessionKey != nil ? sessionKey : store(for: chosen).load()
    }

    /// The last four characters of a service's key, as `aiKeyTail`; nil when none is saved.
    func keyTail(for chosen: AIConnection) -> String? { Self.sameKey(chosen, connection) ? aiKeyTail : savedTail(for: chosen) }

    /// The same, read from where it is kept; "" for a key given for this run only.
    private func savedTail(for chosen: AIConnection) -> String? {
        store(for: chosen).load().map(AIKey.lastFour) ?? (chosen.service == .gemini && sessionKey != nil ? "" : nil)
    }

    /// The key in use: one given for this run only (debug builds), else the saved one.
    var currentKey: String? { savedKey(for: connection) }

    /// The model to talk to: a scripted one when set (tests, debug), else the service with the person's key.
    var languageModel: (any LanguageModel)? {
        scriptedModel ?? currentKey.map { connection.client(key: $0, session: aiSession, usage: nil) }
    }

    func dismissAsk() { ask = .idle }

    /// Asks in a task that the working card's Cancel can stop.
    func ask(_ sentence: String) {
        askTask?.cancel()
        // The task keeps the app model for as long as the question runs.
        askTask = Task { [app] in await app.askEvergreen(sentence) }
    }

    /// Stops the question in flight.
    func cancelAsk() {
        askTask?.cancel()
        askTask = nil
        ask = .idle
    }

    /// Carries out the memory change the person confirmed on its card.
    func confirmPendingMemory() async {
        guard let pending = pendingMemory else { return }
        pendingMemory = nil
        switch pending {
        case .stop(let keys, let title):
            for key in keys { await app.stop(key: key) }
            app.log("Stopped planning around \(title)")
        case .forgetDay(let day):
            await app.forget(.day(day))
            app.log("Forgot \(MemoryForgetControls.dayTitle(day))")
        case .forgetEverything:
            await app.forget(.everything)
            app.log("Forgot everything")
        case .forgetWhich:
            // A question, not a change: its buttons lead to one of the cases above.
            return
        }
        ask = .idle
        if app.weekPlan != nil { await app.planIfPossible() }
    }

    /// Sorts the sentence and lets the right agent answer.
    func askEvergreen(_ sentence: String) async {
        let sentence = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sentence.isEmpty else { return }
        app.lastDecline = nil
        // Forgetting and stopping are recognised by code, before any model: they become a card to confirm.
        if aiConnected, let pending = MemoryCommand.match(sentence, today: LocalTime(app.now, in: app.calendar.timeZone).day, days: app.memoryState.days, rows: app.memoryRows) {
            pendingMemory = pending
            ask = .idle
            return
        }
        guard let model = languageModel else {
            ask = .problem("Connect your AI key first.")
            return
        }
        // Without a model (debug screens and tests) every agent answers from its engine's own rules,
        // so what is shown is still true to what was typed.
        if askWithoutModel {
            await askByRules(sentence)
            return
        }
        ask = .working(nil)
        // The model and its name go together, also when another service is connected while this runs.
        let modelId = modelId
        do {
            let zone = app.calendar.timeZone
            // What Today suggests is there to the person, so "move tomorrow's workout" may mean it before it is added.
            let suggested = app.openSuggestions.compactMap { session in session.after.map { PlanItem(id: session.id, slot: $0) } }
            let planned = (app.plan + suggested).map { ($0.id, ActivityKind(healthType: $0.slot.activityType), LocalTime($0.slot.start, in: zone), $0.slot.minutes) }
            let sorter = CalendarAgent(model: model, modelId: modelId, schema: [:], now: LocalTime(app.now, in: zone), planned: planned,
                                       suggested: Set(suggested.map(\.id)))
            let names = sorter.target(in: " " + sentence.lowercased().replacing("’", with: "'") + " ") != nil
            let routed = try await Router(model: model, modelId: modelId).sort(sentence, memoryCommand: false, namesPlannedWorkout: names)
            guard !Task.isCancelled else { return }
            if routed.fellBack { app.fallbacks["router", default: 0] += 1 }
            let kind = routed.kind
            ask = .working(kind)
            switch kind {
            case .memory, .plan:
                try await answerInWords(sentence, as: kind, with: model, named: modelId)
            case .calendar:
                guard let engine = app.calendarEngine else {
                    ask = .problem("I can’t reach your calendar on this phone just now.")
                    return
                }
                let agent = CalendarAgent(model: model, modelId: modelId, schema: await engine.intentSchema(), now: LocalTime(app.now, in: zone),
                                          planned: planned, suggested: Set(suggested.map(\.id)))
                let read = await agent.intent(for: sentence)
                // The model's intent, or, when it couldn't give one, the sentence read by the engine's own rules.
                let target = read.intent?.targetWorkoutId ?? (read.intent == nil ? agent.target(in: " " + sentence.lowercased().replacing("’", with: "'") + " ") : nil)
                let about = suggested.first { $0.id == target }
                let result: CalendarResult? = if let intent = read.intent {
                    await engine.including(about).plan(intent, memory: app.calendarMemory, now: app.now)
                } else {
                    await engine.including(about).plan(request: sentence, memory: app.calendarMemory, now: app.now)
                }
                if read.source == .rules { app.fallbacks["calendar", default: 0] += 1 }
                // When the sentence asked for two things, the first is done and the person is told to ask again for the other.
                show(result, note: read.more ? "I did the first thing you asked. Ask again for the second." : nil, about: about)
            case .week:
                await answerWithAFreshWeek()
            case .none:
                ask = .answer(agent: .none, text: "That’s not something I do. I plan your training, keep it on your calendar and remember your routine.")
            }
        } catch {
            ask = .problem(AppModel.plain(error))
        }
    }

    /// "Ask Evergreen" with no model: the sentence is sorted by a few words, a
    /// calendar sentence is read by the calendar engine's own rules, and the
    /// plan and memory answers are read straight from the week and the table.
    private func askByRules(_ sentence: String) async {
        let kind = Router.byWords(sentence)
        ask = .working(kind)
        switch kind {
        case .calendar:
            show(await app.calendarEngine?.plan(request: sentence, memory: app.calendarMemory, now: app.now))
        case .week:
            await answerWithAFreshWeek()
        case .plan:
            if app.plannedSessions.isEmpty { await app.planIfPossible() }
            ask = .answer(agent: .plan, text: app.topSuggestion.map { SuggestionWords.headline($0, calendar: app.calendar) }
                ?? "Nothing new to suggest this week.")
        case .memory:
            await app.refreshMemory()
            let lines = app.remembered.prefix(Self.rememberedLines).map(\.text)
            ask = .answer(agent: .memory, text: lines.isEmpty ? "Nothing yet. I learn your routine from your workouts." : lines.joined(separator: " "))
        case .none:
            ask = .answer(agent: .none, text: "That’s not something I do. I plan your training, keep it on your calendar and remember your routine.")
        }
    }

    /// What the calendar engine made of a sentence: its words when there is nothing to place, else the preview.
    private func show(_ result: CalendarResult?, note: String? = nil, about: PlanItem? = nil) {
        guard let result else {
            ask = .problem("I couldn’t work that out. Try saying it another way.")
            return
        }
        if result.proposed.isEmpty, result.question == nil {
            ask = .answer(agent: .calendar, text: result.message)
        } else {
            // The preview waits on Today; nothing is written until it is confirmed.
            app.placement = Placement(sessionKey: about.flatMap { item in app.openSuggestions.first { $0.id == item.id } }.map(AppModel.answerKey),
                                      result: result, note: note ?? nextAfterSkip(result), suggested: about)
            ask = .idle
        }
    }

    /// After a skip, what comes next: "Next: Strength Monday at 12 PM." Nil for anything else, and when nothing is left.
    private func nextAfterSkip(_ result: CalendarResult) -> String? {
        guard result.kind == "cancel" else { return nil }
        let skipped = Set(result.proposed.map(\.id))
        let planned = app.plan.filter { !skipped.contains($0.id) && app.completion(for: $0) == nil }.map(\.slot)
        let next = (planned + app.openSuggestions.filter { !skipped.contains($0.id) }.compactMap(\.after)).filter { $0.start > app.now }.min { $0.start < $1.start }
        return next.map { "Next: \(Activity.title($0)) \(ActionCopy.when($0.start, now: app.now)) at \($0.start.clock)." }
    }

    /// Recommend, then place: the week is planned again, and each session the person accepts goes through the calendar.
    private func answerWithAFreshWeek() async {
        guard let week = await app.planIfPossible(fresh: true) else {
            ask = .problem("I couldn’t plan your week just now. Try again in a moment.")
            return
        }
        let count = app.openSuggestions.count
        ask = .answer(agent: .week, text: [week.summary, count == 0 ? "Nothing new to suggest this week." : "\(count) \(count == 1 ? "suggestion is" : "suggestions are") below. Add the ones you want."]
            .compactMap(\.self).joined(separator: " "))
    }

    /// The memory agent or the plan agent answers in words: the same loop, each with its own instructions and
    /// tools, and its own sentence from the data for when the model's answer can't be shown.
    private func answerInWords(_ sentence: String, as kind: AgentKind, with model: any LanguageModel, named modelId: String) async throws(ModelFailure) {
        let aboutMemory = kind == .memory
        if !aboutMemory, app.plannedSessions.isEmpty { await app.planIfPossible() }
        let loop = AgentLoop(model: model, modelId: modelId, system: aboutMemory ? MemoryAgent.system : PlanTalk.system,
                             tools: aboutMemory ? MemoryAgent.tools(app) : PlanTalk.tools(app))
        let result = try await loop.run(sentence)
        guard !Task.isCancelled else { return }
        // An answer carrying the system's own words is never shown: the same thing is said from the data instead.
        let fallback = aboutMemory ? MemoryAgent.fallback(app) : PlanTalk.fallback(app)
        switch result.ending {
        case .answered(let text):
            if ShownText.problem(with: text) != nil { app.fallbacks[kind.rawValue, default: 0] += 1 }
            // A change to memory waiting on its card is the answer.
            ask = pendingMemory != nil ? .idle : .answer(agent: kind, text: ShownText.shown(text, else: fallback))
        case .cancelled:
            ask = .idle
        case .tooManySteps, .stopped:
            app.fallbacks[kind.rawValue, default: 0] += 1
            ask = pendingMemory != nil ? .idle : .answer(agent: kind, text: fallback)
        }
    }
}
