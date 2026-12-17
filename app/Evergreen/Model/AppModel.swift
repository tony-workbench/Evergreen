import Foundation
import Observation
import SwiftData
import os

/// The one model the views read (`@Environment(AppModel.self)`). It keeps the
/// clock and the day, Apple Health, the tick that runs the rules, and
/// notifications, and it owns the parts that do the rest: the plan store,
/// memory, the week's suggestions, Ask Evergreen and the triggers. What those
/// parts hold is reached through it (the `AppModel+…` files forward to them).
@Observable
@MainActor
final class AppModel {
    /// The saved plan: the run, the actions and what they add up to (PlanStore.swift).
    let store: PlanStore
    /// What is remembered, and stopping and forgetting it (MemoryModel.swift).
    @ObservationIgnored private(set) lazy var memoryModel = MemoryModel(app: self, memory: firstMemory)
    /// "Ask Evergreen" and the AI key behind it (AskEvergreen.swift).
    @ObservationIgnored private(set) lazy var asking = AskEvergreen(app: self, key: aiKeyStore)
    /// The week's suggestions, the person's answers and placing what they accept (WeekSuggestions.swift).
    @ObservationIgnored private(set) lazy var week = WeekSuggestions(app: self)
    let persona: PersonaKey
    /// What Evergreen last read from Apple Health, for the person's own week (`.me`).
    var health = UnitTests.running ? HealthHistory() : .cached()
    @ObservationIgnored let healthReader: any HealthReading
    /// The last good answer, decoded once from `run.lastResponse`.
    var response: TickResponse?

    /// Follows the phone: a new time zone or region is picked up without a relaunch.
    let calendar: Calendar
    /// A clock to read instead of the device's (tests give a fixed one).
    @ObservationIgnored let clock: (@Sendable () -> Date)?
    /// Whether the phone is unlocked, instead of asking the device (tests).
    @ObservationIgnored var unlocked: (@MainActor () -> Bool)?
    @ObservationIgnored let notifier = Notifier()
    /// Writes a finished home workout to Apple Health; tests give one that counts.
    @ObservationIgnored var writeStrength: @Sendable (Date, Date) async -> Bool = { await WorkoutWriter.saveStrength(start: $0, end: $1) }
    /// Turns an event's typed place into a coordinate, for telling days out; tests give a fake.
    @ObservationIgnored var geocoder: any PlaceGeocoding = SystemGeocoder()
    /// Makes the phone's location to the given accuracy in metres, for "far from home" and setting home; tests give a fake.
    @ObservationIgnored var deviceLocation: @MainActor (Double) -> any LocationProviding = { DeviceLocation(accuracy: $0) }
    /// The memory engine this model started with; one that couldn't be opened then can be opened later.
    @ObservationIgnored private let firstMemory: MemoryEngine?
    /// The memory engine in use; nil while there is none.
    var memory: MemoryEngine? { memoryModel.memory }
    /// Opens the saved store and memory once the phone is unlocked, when the app started with it locked (AppModel+Locked.swift).
    @ObservationIgnored let openStore: @MainActor () -> Storage.Opened
    /// False for a throwaway model, which never touches the device or the network.
    @ObservationIgnored let onDevice: Bool
    /// The real triggers: rain on an outdoor workout, distance on the running shoes (AppModel+Triggers.swift).
    let triggers = TriggerCenter()
    /// Where the person's AI key is kept.
    @ObservationIgnored let aiKeyStore: AIKey
    /// Where the Automatic switches and the last update time are kept (tests give their own).
    @ObservationIgnored var settings: UserDefaults
    /// How often a step fell back to its rules because the AI couldn't do it, by step.
    @ObservationIgnored var fallbacks: [String: Int] = [:]
    /// Set when the saved plan couldn't be read and the app began again; said once on Today, then cleared.
    var startedFreshNotice = false
    /// Goes up once a minute, so what depends on the time of day is read again.
    var minute = 0
    /// The busy times on the person's other calendars, as last read (on a tick or a calendar change).
    var busyCache: [Busy] = []
    /// Time ahead that Google was too full to be read for (`busyForPlanning`).
    var unreadBusy: [Busy] = []
    /// These count the calendar's readings, the days' and the week's fillings, so an older one that ends late changes nothing.
    @ObservationIgnored var busyReads = 0
    @ObservationIgnored var dayKindReads = 0
    @ObservationIgnored var homeWeekFills = 0
    /// When the AI has to have answered in a background refresh (`Refresh.run`); nil with the app open.
    @ObservationIgnored var aiDeadline: ContinuousClock.Instant?
    /// How the last change written to the plan went.
    @ObservationIgnored var lastWrite = PlacementOutcome.written
    /// The person's Google Calendar, when they connected it.
    let google: GoogleCalendar
    /// The calendar may be read but holds nothing, and the person hasn't said that is right (`refreshBusy`).
    var calendarLooksEmpty = false
    /// All-day and free events with a place, read with `busyCache`; they only tell days out from days at home.
    @ObservationIgnored var placedCache: [Busy] = []
    /// The places found for events, kept for the settings in use (`placeMemory`, AppModel+Rules.swift).
    @ObservationIgnored var placeMemoryKept: PlaceMemory?
    /// The workouts a meeting landed on, as last looked at (AppModel+Clashes.swift).
    var clashes: [MeetingClash] = []
    /// What came of the last answer about a clash, when it wasn't done as asked.
    var clashNote: String?
    /// Workouts the person deleted from their calendar, until they say OK or put them back (AppModel+CalendarEdits.swift).
    var calendarRemovals: [CalendarRemoval] = []
    /// Looks again at an event that is gone, once it is certain (AppModel+CalendarEdits.swift).
    @ObservationIgnored var missingEventTask: Task<Void, Never>?
    /// The last few things that happened, newest first, for a look at what it did while testing.
    var activity: [String] = []
    /// Notes already shown in the hero on an earlier launch, and the ones shown on this one.
    @ObservationIgnored var notesShownNow: Set<String> = []
    /// What to look at to replace worn running shoes, once found; and whether the card was put off for now.
    var shoeAdvice: ShoeAdvice?
    var shoeCardPutOff = false
    /// Goes up each time something is worth a cheer (a workout done, a session added); the buddy watches it.
    var celebration = 0
    /// The rules the person set (Model/UserRules.swift); off until they answer "How you train" or import a profile.
    var userRules = UserRules()
    /// Each of the next eight days as home, out or rest, worked out on the phone (AppModel+Rules.swift).
    var dayKinds: [String: DayKind] = [:]
    /// The week the rules make: each day's kind, focus, time and fallbacks (Model/HomeWeek.swift).
    var homeWeek: HomeWeek?
    /// What each day at home of that week holds, by day; filled after the week is worked out.
    var homeWeekContent: [String: WorkoutContent] = [:]
    /// Said at the top of the week table when the week can't reach its aim ("This week has 4 sets of…").
    var homeWeekNote: String?
    /// The days whose movements the AI chose (and code passed), with its one sentence on why, shown as picked by AI.
    var homeWeekReasons: [String: String] = [:]
    /// Where the week table's load stands (`loadHomeWeek()`): loading, ready, offline (the AI couldn't be reached,
    /// so the week stands on the rules' content) or failed (no week could be worked out).
    var homeWeekLoad: HomeWeekLoad = .loading
    /// Whether the AI couldn't be reached the last time the week's content was filled in.
    var homeWeekOffline = false
    /// What the person did on the workout page (Model/WorkoutLog.swift).
    var workoutLog = WorkoutLog()
    /// Set by "Start" on a reminder, or a tap on one (AppModel+Reminders.swift): the root view goes there and sets it back to nil.
    var workoutRoute: WorkoutRoute?
    /// Today's session asked for by a reminder, as the screens read it before `workoutRoute`: setting it false clears that route.
    var workoutRequested: Bool {
        get { workoutRoute == .session }
        set {
            if newValue { workoutRoute = .session } else if workoutRoute == .session { workoutRoute = nil }
        }
    }
    /// Every movement's words, read from the engine once (AppModel+Workout.swift).
    var movements: [Movement] = []
    /// The movements the rules and the log leave closed (no things for it, left out, "can't do", not earned yet), from the
    /// engine's own check; nil until it was asked. "Swap" offers none of them (AppModel+Workout.swift).
    var closedMovements: Set<MovementID>?
    /// Whether notifications are allowed.
    var notificationAccess: NotificationAccess = .notAsked

    /// Counts ticks so only the newest one's answer is applied. Ticks overlap
    /// (a calendar change right after an answer), and one that waited longer
    /// for memory or the calendar must not replace a newer one.
    @ObservationIgnored private var latestTick = 0
    /// Waits for a burst of calendar changes to settle before ticking.
    @ObservationIgnored private var calendarChangeTask: Task<Void, Never>?
    /// The rain check waiting for a burst of calendar changes to settle.
    @ObservationIgnored var rainRecheckTask: Task<Void, Never>?
    /// The rule changes the workout page's buttons started, saved one after another (`pageSaved()`, AppModel+WorkoutPage.swift).
    @ObservationIgnored var pageSave: Task<Void, Never>?

    /// What a model is made with besides its store: everything outside it, each with the device's own as the default.
    /// Tests and seeded launches give their own.
    struct Setup {
        /// The memory engine over this phone's memory folder; nil runs without memory.
        var memory: MemoryEngine? = MemoryEngine.standard()
        /// False makes a throwaway model, which plays scripted steps: the real rules and screens, but nothing touches
        /// the calendar, notifications, Apple Health or the network.
        var onDevice = true
        var aiKey = AIKey()
        /// The switches, rules, log and week it keeps.
        var settings: UserDefaults = UnitTests.running ? UnitTests.freshSettings() : .standard
        /// A history to start from instead of this phone's Apple Health.
        var health: HealthHistory?
        var calendar: Calendar = .autoupdatingCurrent
        var clock: (@Sendable () -> Date)?
        var calendarSync: (any PlanCalendar)?
        var healthReader: any HealthReading = HealthReader()
        /// Google Calendar, read beside the phone's own.
        var google: GoogleCalendar?
        /// The phone was locked at launch, so the store is an empty one in memory until `openStore` can open the saved one.
        var isStandIn = false
        var openStore: @MainActor () -> Storage.Opened = { Storage.open(unlocked: true) }
    }

    init(context: ModelContext, setup: Setup = Setup()) {
        calendar = setup.calendar
        clock = setup.clock
        healthReader = setup.healthReader
        google = setup.google ?? (setup.onDevice && !UnitTests.running ? GoogleCalendar() : .throwaway())
        aiKeyStore = setup.aiKey
        settings = setup.settings
        onDevice = setup.onDevice
        firstMemory = setup.memory
        openStore = setup.openStore
        let today = calendar.startOfDay(for: setup.clock?() ?? Date())
        store = PlanStore(context: context, today: today, calendarSync: setup.calendarSync ?? CalendarSync(), isStandIn: setup.isStandIn)
        persona = store.run.personaKey
        // Health is the only history. A model off the device (a seeded launch) never reads this phone's.
        if let seeded = setup.health { health = seeded } else if !setup.onDevice { health = HealthHistory() }
        useKeyFromEnvironment()
        store.onCalendarEdits = { [weak self] in self?.takeOver($0) }
        if setup.onDevice {
            onboardOnlyOnce()
            // Before the day is opened and the calendar follows it: an event's words come from these.
            readWhatThePhoneKeeps()
        }
        openDay(today)
        guard onDevice else { return }
        Logger.model.notice("Started \(AppVersion.label, privacy: .public), store \(self.store.isStandIn ? "locked" : "open", privacy: .public)")
        listenToTheDevice()
    }

    /// The saved store is open in place of the empty one a locked launch started with: the day and what is kept, as `init` does.
    func openedSavedStore() {
        onboardOnlyOnce()
        if health.readAt == nil { health = UnitTests.running ? health : .cached() }
        readWhatThePhoneKeeps()
        openDay(calendar.startOfDay(for: now))
    }

    /// The "started fresh" line was already said (`dismissFreshStartNotice`): kept in `settings`, or in the standard
    /// defaults by a build from before `settings` held it.
    private var freshStartWasSaid: Bool {
        settings.bool(forKey: Self.freshStartSaidKey) || (!UnitTests.running && UserDefaults.standard.bool(forKey: Self.freshStartSaidKey))
    }

    /// A model for a seeded launch: `onDevice: false` keeps it off the device (see `Setup`).
    convenience init(context: ModelContext, memory: MemoryEngine?, onDevice: Bool) {
        self.init(context: context, setup: Setup(memory: memory, onDevice: onDevice))
    }

    /// Kept in `settings` beside the store: set once the first setup is done, and how far it got until then.
    private static let onboardedKey = "onboarded_once", onboardingStepKey = "onboarding_step"

    /// The first setup is gone through once. When the store couldn't be opened and a new one began, it isn't asked again.
    private func onboardOnlyOnce() {
        if settings.bool(forKey: Self.onboardedKey) { run.onboarded = true } else if run.onboarded { settings.set(true, forKey: Self.onboardedKey) }
    }

    /// The page of the first setup the person is on, so closing the app halfway goes on from there.
    var onboardingStep: Int {
        get { settings.integer(forKey: Self.onboardingStepKey) }
        set { settings.set(newValue, forKey: Self.onboardingStepKey) }
    }

    /// For checking against the real API without anyone typing a key: a debug build launched with GEMINI_API_KEY in its
    /// environment uses it for this run, in memory only.
    private func useKeyFromEnvironment() {
        #if DEBUG
            if onDevice, let given = ProcessInfo.processInfo.environment["GEMINI_API_KEY"], !given.isEmpty {
                asking.sessionKey = given
                asking.aiKeyTail = asking.aiKeyTail ?? ""
            }
        #endif
    }

    /// Opens on `today`: a new day keeps everything the person added and starts again only what belonged to the day itself;
    /// the same day picks up its last answer. Then saves.
    private func openDay(_ today: Date) {
        if run.storyDay != today {
            startDay(today)
        } else {
            response = run.lastResponse.flatMap { data in
                Logger.model.attempt("The last answer couldn't be read") { try JSONDecoder.contract.decode(TickResponse.self, from: data) }
            }
        }
        save()
    }

    /// The rules, the workout log and the week, as kept on this phone.
    private func readWhatThePhoneKeeps() {
        userRules = UserRules.load(from: settings)
        workoutLog = store.workoutLog(importing: settings)
        homeWeek = HomeWeek.load(from: settings)
        calendarRemovals = CalendarRemoval.all(in: settings)
        forgetPastRemovals()
        if Storage.startedFresh, !freshStartWasSaid { startedFreshNotice = true }
    }

    /// The calendar, the notifications' buttons, Apple Health and the triggers.
    private func listenToTheDevice() {
        calendarSync.onChange = { [weak self] in self?.calendarChanged() }
        google.onChange = { [weak self] in Task { await self?.googleEventsChanged() } }
        notifier.onOpen = { [weak self] in Task { await self?.tick() } }
        notifier.onClashAnswer = { [weak self] answer, offer in await self?.answerClash(answer, offer: offer) }
        notifier.onWorkoutAction = { [weak self] action, day in await self?.handleWorkoutAction(action, day: day) }
        notifier.onPickTime = { [weak self] clock, day in await self?.pickTime(clock, day: day) }
        notifier.onDelivered = { [weak self] in self?.moveMissedHomeTimes() }
        Task { await refreshNotifications() }
        if persona.isReal { Task { await refreshHealth() } }
        startTriggers(
            busy: { [weak self] in
                guard let self else { return [] }
                let today = self.calendar.startOfDay(for: self.now)
                let events = await self.google.events(from: today, calendar: self.calendar)
                return Busy.together(await self.calendarSync.busyTimes(from: today), events.busy) + events.unread(from: today, calendar: self.calendar)
            },
            notify: { [weak self] copy, id in await self?.notifyNow(copy, id: id) ?? false })
    }

    // MARK: The saved plan, as views and the other parts read it

    var run: Run { store.run }
    var calendarSync: any PlanCalendar { store.calendarSync }
    var calendarAccess: CalendarAccess { store.calendarAccess }
    var appliedActions: [AgentAction] { store.appliedActions }
    var undoneIds: Set<String> { store.undoneIds }
    var loggedWorkouts: [Workout] { store.loggedWorkouts }
    var suggestionAnswers: [String: SuggestionAnswer] { store.suggestionAnswers }

    func isUndone(_ action: AgentAction) -> Bool { store.isUndone(action) }

    func record(_ action: AgentAction) { store.record(action) }

    // MARK: Derived

    var onboarded: Bool { run.onboarded }

    var clockMinutes: Int? { run.clockMinutes }
    var storyDay: Date { run.storyDay }

    var now: Date {
        if let clock { return clock() }
        // Only a throwaway model has a fixed clock; the app runs on real time.
        guard !onDevice, let minutes = run.clockMinutes else { return Date() }
        return calendar.date(byAdding: .minute, value: minutes, to: storyDay) ?? Date()
    }

    /// Nothing is on a person's plan until they add it: the week arrives as
    /// suggestions. Only a throwaway model starts from a fixed week.
    var basePlan: [PlanItem] {
        persona.isReal ? [] : PinnedPlan.items(for: persona, storyDay: storyDay, calendar: calendar)
    }

    /// Where the person's history begins: Apple Health's first workout.
    var historyStart: Date {
        return health.historyStart.map { calendar.startOfDay(for: $0) } ?? storyDay
    }

    /// The sessions the person added, with the moves of them on top.
    var plan: [PlanItem] { store.plan(on: basePlan, calendar: calendar) }

    var workouts: [Workout] {
        health.workouts + loggedWorkouts
    }

    /// Newest first.
    var feed: [AgentAction] { appliedActions.reversed() }

    /// Whether a week can be planned: an AI key is connected.
    var plannerAvailable: Bool { aiConnected }

    func completion(for item: PlanItem) -> Completion? {
        response?.completions.first { $0.planItemId.text == item.id }
    }

    func isMissed(_ item: PlanItem) -> Bool {
        completion(for: item) == nil && item.slot.end.addingTimeInterval(StandInAgent.grace) <= now
    }

    // MARK: Agent

    /// Ticks now, then every minute while the app is on screen, so a window that
    /// passes with the app open is still noticed.
    func keepTicking() async {
        await tick()
        // After that the full tick runs on a change (the calendar, coming forward, an answer).
        // Each minute only moves the clock the screen reads, so a passed workout shows as missed.
        while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(ClockUnits.secondsPerMinute)) } catch { return }
            minute += 1
            moveMissedHomeTimes()
            // A workout whose time has just passed needs the full tick once.
            if plan.contains(where: { abs($0.slot.end.addingTimeInterval(StandInAgent.grace).timeIntervalSince(now)) < ClockUnits.minute }) { await tick() }
        }
    }

    /// Nothing is looked at while the phone is locked: the plan and Apple Health can't be read then.
    func tick() async {
        openWhatWasLocked()
        guard canReadKept else { return }
        latestTick += 1
        let thisTick = latestTick
        // The first tick after launch rolls memory first, so a shoe pick already has it.
        if !memoryRead { await syncMemory() }
        // What the person changed on the calendar comes first: a workout they moved off a meeting there is no clash.
        await readCalendarEdits()
        let busy = Automatic.meetings.isOn(settings) ? await refreshBusy() : []
        guard thisTick == latestTick else { return }
        if Automatic.meetings.isOn(settings) { triggers.settleChosen(plan: plan, busy: busy) }
        apply(StandInAgent().tick(snapshot(busy: busy)))
        await syncMemory()
    }

    /// What the rules look at, as it is now.
    func snapshot(busy: [Busy]) -> TickSnapshot {
        TickSnapshot(
            now: now, timeZone: calendar.timeZone.identifier, plan: plan.filter { !store.missingOnCalendar.contains($0.id) },
            workouts: workouts, undone: appliedActions.filter(isUndone), kept: triggers.keptClashes, busy: busy)
    }

    private func apply(_ response: TickResponse) {
        if let before = self.response, response.completions.count > before.completions.count { celebration += 1 }
        self.response = response
        run.lastResponse = Logger.model.attempt("The answer couldn't be kept") { try JSONEncoder.contract.encode(response) }
        save()
        show(response.clashes)
    }

    // MARK: Person's choices

    func undo(_ action: AgentAction) {
        guard store.undo(action) else { return }
        save()
        Task {
            await undoHomeDay(action)
            await tick()
        }
    }

    /// Takes a workout off the plan for good: the action that added it and every move of it since.
    func remove(_ item: PlanItem) {
        store.takeOff(item)
        save()
        Task { await tick() }
    }

    /// What a move the person made says in the feed.
    nonisolated static let pickedReason = String(localized: "You picked this time.")

    /// "Pick another time": logged as the person's own move so it shows in the feed. Its length stays the same.
    func move(_ item: PlanItem, to start: Date, byItself: Bool = false, reason: String = AppModel.pickedReason) {
        move(item, to: (start, start.addingTimeInterval(item.slot.end.timeIntervalSince(item.slot.start))), byItself: byItself, reason: reason)
    }

    /// A move that sets the end too, so its length can change (a resize). A time the person chose stands, also on a meeting
    /// that is there; with `byItself` they didn't, so one there is asked about.
    func move(_ item: PlanItem, to times: (start: Date, end: Date), byItself: Bool = false, reason: String = AppModel.pickedReason) {
        let after = Slot(start: times.start, end: times.end, activityType: item.slot.activityType)
        record(
            AgentAction(
                id: "user-move-\(UUID().uuidString)", kind: .move, planItemId: PlanEntryID(item.id),
                before: item.slot, after: after, reason: reason, createdAt: now
            ))
        if !byItself { triggers.choose(item.id, after) }
        save()
        Task { await tick() }
    }

    /// Onboarding's calendar step, and "Turn on Calendar" before anyone has
    /// been asked. Puts the plan on the calendar if access is granted, and looks again at what was made without it: a
    /// preview on screen was shown as if the week were free.
    func requestCalendarAccess() async {
        await store.requestCalendarAccess()
        syncCalendar()
        guard calendarAccess == .on else { return }
        await refreshBusy()
        await week.renewPlacement()
    }

    /// Calendar changes come in bursts: the plan waits this long for one to end.
    private static let calendarSettles: Duration = .seconds(1)

    /// Something changed on the phone's calendars, maybe a meeting on a
    /// workout, or a workout's own event. The app's own writes land here too; a tick that
    /// changes nothing writes nothing, so this settles.
    private func calendarChanged() {
        calendarChangeTask?.cancel()
        calendarChangeTask = Task {
            try? await Task.sleep(for: Self.calendarSettles)
            guard !Task.isCancelled else { return }
            await tick()
            // The week the rules make follows the calendar during the day too, for the days it changes.
            await checkHomeWeek()
        }
    }

    /// Starts clean: a reinstall keeps calendar events, so clear the plan's old
    /// events before the first plan syncs.
    func completeOnboarding() {
        if onDevice { calendarSync.removeAllEvents(around: storyDay) }
        run.onboarded = true
        settings.set(true, forKey: Self.onboardedKey)
        settings.removeObject(forKey: Self.onboardingStepKey)
        save()
        Task {
            await refreshHealth()
            await tick()
            await checkTriggers(foreground: true)
        }
    }

    // MARK: Storage

    /// Moves on to a new day: the plan is kept, and the week and what is done are worked out again.
    private func startDay(_ day: Date) {
        store.startDay(day)
        weekPlan = nil
        response = nil
    }

    /// Called when the app comes forward and when the clock changes much
    /// (midnight, a new time zone): if the day has moved on, the app does too.
    /// True when it did.
    @discardableResult
    func refreshDay() -> Bool {
        openWhatWasLocked()
        let today = calendar.startOfDay(for: clock?() ?? Date())
        guard onDevice, canReadKept, run.storyDay != today else { return false }
        startDay(today)
        save()
        return true
    }

    /// Saves the run, refreshes what views read, then brings the
    /// Evergreen calendar in line with the plan. Every change to the run
    /// goes through here. While the phone is locked the change waits in memory (`openWhatWasLocked`).
    func save() {
        store.save(toDisk: canReadKept)
        syncCalendar()
        Task { await scheduleNotifications() }
    }

    /// Puts the plan on the calendar, from the device and only while it is unlocked.
    func syncCalendar() {
        guard onDevice, deviceUnlocked, !store.isStandIn else { return }
        let marks = CalendarEntry.Marks(notes: calendarNotes, done: userRules.isOn ? Set(workoutLog.doneDays) : [], notesKnown: calendarNotesKnown)
        store.syncCalendar(plan, calendar: calendar, marks: marks)
    }
}
