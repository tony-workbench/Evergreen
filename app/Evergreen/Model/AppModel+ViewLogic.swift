import Foundation
import os

/// What the screens decide, kept out of the views so it can be tested: changing an answer in My rules (the rest-day
/// chips, the time pickers, the steppers' ranges, the problems shown under a section, importing a profile, the movements
/// by what they work) or "How you train", finishing or skipping "How you train", the first-setup permission rows, saying
/// the fresh start once, what "What I remember" shows, Today's other suggestions and older "Not now" lines, the
/// suggestion card's chips, when the week table works the week out again and how it names a past day, and the few
/// counts and lists the Settings screens show.

// MARK: Rules answers

/// One of the session lengths "How you train" offers.
struct SessionLength: Equatable, Sendable {
    let min: Int
    let max: Int

    /// "20–25 min".
    var words: String { String(localized: "\(min)–\(max) min") }
}

extension UserRules {
    /// The lengths "How you train" offers, shortest first.
    static let lengthChoices = [SessionLength(min: 15, max: 20), SessionLength(min: 20, max: 25), SessionLength(min: 30, max: 40)]
    /// The usual one (20–25 minutes), shown for lengths set somewhere else.
    static let usualLengthChoice = 1

    /// Which of `lengthChoices` the rules hold; setting one sets both ends of the session.
    var lengthChoice: Int {
        get { Self.lengthChoices.firstIndex { $0.min == sessionMin && $0.max == sessionMax } ?? Self.usualLengthChoice }
        set {
            guard Self.lengthChoices.indices.contains(newValue) else { return }
            sessionMin = Self.lengthChoices[newValue].min
            sessionMax = Self.lengthChoices[newValue].max
        }
    }

    /// Turns one thing to train with on or off, keeping the list in the order the screens show it.
    mutating func setEquipment(_ thing: Equipment, on: Bool) {
        equipment = Equipment.allCases.filter { $0 == thing ? on : equipment.contains($0) }
    }

    /// Leaves a movement out for good, or takes it back. Each movement is listed once.
    mutating func setLeftOut(_ id: MovementID, _ leftOut: Bool) {
        avoid.removeAll { $0 == id.text }
        if leftOut { avoid.append(id.text) }
    }

    /// A rest-weekday chip tapped: the day goes if it was there and comes in if it wasn't, keeping Monday first.
    static func toggling(_ day: Int, in days: [Int]) -> [Int] {
        days.contains(day) ? days.filter { $0 != day } : (days + [day]).sorted()
    }

    /// What a time picker shows for a time that can't be read: noon.
    static let unreadableClockMinutes = 12 * ClockUnits.minutesPerHour

    /// An "HH:MM" answer as that time on `day`, for a time picker; noon when it can't be read.
    static func date(ofClock clock: String, on day: Date, calendar: Calendar) -> Date {
        let total = Self.minutes(clock) ?? Self.unreadableClockMinutes
        let hour = total / ClockUnits.minutesPerHour
        let minute = total % ClockUnits.minutesPerHour
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
    }

    /// A time picked as the "HH:MM" answer the rules keep.
    static func clock(of date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "%02d:%02d", parts.hour ?? 0, parts.minute ?? 0)
    }

    /// What the "Shortest" stepper allows: from the shortest session the rules take up to the longest answer.
    var shortestRange: ClosedRange<Int> { Self.shortestSession...max(Self.shortestSession, sessionMax) }

    /// What the "Longest" stepper allows: from the shortest answer up to the longest session the rules take.
    var longestRange: ClosedRange<Int> { min(sessionMin, Self.longestSession)...Self.longestSession }

    /// Whether the person trains with this thing.
    func has(_ thing: Equipment) -> Bool { equipment.contains(thing) }

    /// Whether a movement is left out for good.
    func isLeftOut(_ id: MovementID) -> Bool { avoid.contains(id.text) }

    /// The problems with the answers that a section shows under itself, in the rules' own order.
    func shownProblems(_ kinds: [Problem]) -> [Problem] {
        problems.filter { kinds.contains($0) }
    }

    /// My rules › Movements: how many are left out and how many can't be done yet, or "All open".
    var movementsSummary: String {
        let cannot = movements.values.filter { $0 == .cannot }.count
        let said = [avoid.isEmpty ? nil : String(localized: "\(avoid.count) left out"), cannot == 0 ? nil : String(localized: "\(cannot) can’t do yet")]
            .compactMap { $0 }
        return said.isEmpty ? String(localized: "All open") : said.joined(separator: ", ")
    }
}

extension AppModel {
    /// "Continue" on "How you train": at home, the answers become the rules and turn them on; "somewhere else" leaves
    /// them as they were (off), so the week keeps being built from the days the person already trains.
    func answerHowYouTrain(_ rules: UserRules, atHome: Bool) {
        guard atHome else { return }
        var answered = rules
        answered.isOn = true
        keepRules(answered)
    }

    /// "Skip" on "How you train": the usual rules, on, which Settings › My rules can change.
    func skipHowYouTrain() {
        var usual = UserRules()
        usual.isOn = true
        keepRules(usual)
    }

    /// Keeps the rules without planning again: during the first setup the week is planned once setup is done.
    private func keepRules(_ rules: UserRules) {
        userRules = rules
        rules.save(to: settings)
    }

    /// My rules › Movements: the movements of the library that work one pattern ("lower_push", "core" …), in library order.
    func movements(working pattern: String) -> [Movement] {
        movements.filter { $0.pattern == pattern }
    }

    /// "Import a profile…": the file picked, read and taken into `rules`; nil when nothing was picked.
    func importProfile(from picked: Result<URL, Error>, onto rules: UserRules) -> ProfileImport? {
        guard case .success(let url) = picked else { return nil }
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        guard let data = Logger.model.attempt("The profile file couldn't be read", { try Data(contentsOf: url) }) else {
            return .problem(ProfileImport.unreadable)
        }
        return importProfile(data, onto: rules)
    }

    /// A profile's answers taken into `rules`. Every movement it names has to be in the library, which is read when
    /// My rules opens.
    func importProfile(_ data: Data, onto rules: UserRules) -> ProfileImport {
        do {
            return .imported(try rules.importing(data, library: Set(movements.map(\.id.text))))
        } catch UserRules.ImportError.outOfRange {
            return .problem(ProfileImport.outOfRange)
        } catch {
            return .problem(ProfileImport.unreadable)
        }
    }
}

/// How "Import a profile…" ended: the rules with the profile's answers in them, or what to say, with nothing changed.
enum ProfileImport: Equatable, Sendable {
    case imported(UserRules)
    case problem(String)

    static let outOfRange = String(localized: "That profile has a value I can’t use, so nothing was changed.")
    static let unreadable = String(localized: "That file couldn’t be read as a profile, so nothing was changed.")
}

extension AppModel {
    // MARK: Fresh start

    /// Set once the person has read that the saved plan couldn't be read and a fresh one began.
    static let freshStartSaidKey = "fresh_start_said"

    /// "OK" on that line: it goes, and isn't said again.
    func dismissFreshStartNotice() {
        startedFreshNotice = false
        settings.set(true, forKey: Self.freshStartSaidKey)
    }
}

// MARK: The week table

extension HomeWeek.Day {
    /// "Wednesday 25 Nov", the way the week table names a day that isn't today: the same words as the date on Today.
    var title: String { AppModel.EarlierDay.title(day) }
}

extension AppModel.EarlierDay {
    /// "Monday 30 Nov", the way the week table's rows name a day, written like the date at the top of Today; the day
    /// itself when it can't be read.
    var title: String { Self.title(day) }

    static func title(_ iso: String, calendar: Calendar = .current) -> String {
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        guard parts.count == ClockUnits.dayKeyParts,
            let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: ClockUnits.noonHour))
        else {
            return iso
        }
        var style = Date.FormatStyle.dateTime.weekday(.wide).month(.abbreviated).day()
        style.timeZone = calendar.timeZone
        return date.formatted(style.locale(calendar.locale ?? .current))
    }

    /// A clock of a day ("18:10" on "2026-11-24") written the way the rest of the app writes a time; the clock itself when
    /// it can't be read.
    static func shownClock(_ clock: String, on day: String, calendar: Calendar = .current) -> String {
        guard let date = WorkoutReminders.date(day, clock: clock, calendar: calendar) else { return clock }
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = calendar.timeZone
        return date.formatted(style.locale(calendar.locale ?? .current))
    }
}

// MARK: First-setup permissions

/// The permissions the first setup asks for, in the order the page shows them.
enum SetupPermission: String, CaseIterable, Sendable {
    case calendar, health, notifications
}

/// Where one permission stands on the first-setup page.
enum PermissionState: Equatable, Sendable {
    /// Not asked yet: "Allow".
    case ask
    /// Asked, with no way to tell the answer (Apple Health never says): shown as allowed.
    case asked
    case on
    case off

    init(on: Bool, asked: Bool) {
        self = on ? .on : asked ? .off : .ask
    }
}

extension AppModel {
    /// Where a permission stands. `asked` holds the rows the person has tapped on this page, for the ones the system
    /// can't be asked about (Apple Health) or doesn't report at once.
    func permissionState(_ permission: SetupPermission, asked: Set<SetupPermission>) -> PermissionState {
        if Self.fakesPermissionAnswers { return asked.contains(permission) ? .on : .ask }
        switch permission {
        case .calendar:
            return PermissionState(on: calendarAccess == .on, asked: calendarAccess != .notAsked)
        case .health:
            return asked.contains(.health) ? .asked : .ask
        case .notifications:
            return PermissionState(on: notificationAccess == .on, asked: notificationAccess != .notAsked)
        }
    }

    /// Shows the system's prompt for a permission. A "no" never blocks the app.
    func askPermission(_ permission: SetupPermission) async {
        if Self.fakesPermissionAnswers { return }
        switch permission {
        case .calendar: await requestCalendarAccess()
        case .health: await Permissions.requestHealth()
        case .notifications: await requestNotificationAccess()
        }
    }

    /// Debug UI tests only (`-uiFakePermissions`): every "Allow" answers yes at once, with no system prompt.
    static var fakesPermissionAnswers: Bool {
        #if DEBUG
            return UITestArguments.fakesPermissions()
        #else
            return false
        #endif
    }
}

// MARK: What I remember

/// One sentence on "What I remember", with the row behind it when it can be stopped.
struct MemorySentence: Equatable, Identifiable, Sendable {
    var key: String?
    var text: String
    /// The other lines said in this one sentence (`VolumeWords`): its Stop stops them too.
    var alsoStops: [String] = []

    /// Every key its Stop stops.
    var keys: [String] { (key.map { [$0] } ?? []) + alsoStops }

    /// The row's key, or the words for a line that can't be stopped.
    var id: String { key ?? text }
}

/// What one group of "What I remember" shows: patterns with their days, the body's figures, and the other sentences.
struct MemoryGroupShown {
    var patterns: [MemoryPattern]
    var figures: [BodyFigure]
    var sentences: [MemorySentence]

    var isEmpty: Bool { patterns.isEmpty && figures.isEmpty && sentences.isEmpty }
}

extension AppModel {
    /// Sleep, resting heart rate and load are the body's, whatever group their row carries.
    static let memoryBodyKinds = ["sleep", "resting_hr", "load"]

    /// What a group shows from the usable rows. A row shown as a body figure isn't said again as a sentence; before
    /// there is a table at all, the brief's own lines stand in.
    func memoryShown(_ group: MemoryBrief.Group) -> MemoryGroupShown {
        let usable = memoryRows.filter(\.isUsable)
        if usable.isEmpty {
            let split = MemoryPattern.split(memoryBrief.lines(group))
            return MemoryGroupShown(patterns: split.patterns, figures: [], sentences: Self.briefSentences(split.others, thin: thinMemoryWords))
        }
        let rows = usable.filter { (Self.memoryBodyKinds.contains($0.kind) || $0.group == "body") == (group == .body) }
        let split = MemoryPattern.split(rows)
        // Figures side by side only when there are two or more; a lone figure is said as its sentence, with its Stop.
        let found = group == .body ? BodyFigure.figures(rows) : []
        let figures = found.count > 1 ? found : []
        let sentences = Self.rowSentences(split.others.filter { row in !figures.contains { $0.key == row.key } })
        return MemoryGroupShown(patterns: split.patterns, figures: figures, sentences: sentences)
    }

    /// The table's rows as sentences, with how much the person trains said once: the weekly count and the count by
    /// activity become one sentence in the place of the first of them.
    static func rowSentences(_ rows: [MemoryRow]) -> [MemorySentence] {
        let volume = rows.first { $0.kind == "weekly_volume" }
        let perWeek = volume.flatMap { $0.data["workoutsPerWeek"]?.number }.map(VolumeWords.perWeek)
        let mix = rows.first { VolumeWords.parts(row: $0) != nil }
        guard let volume, let perWeek, let mix, let found = VolumeWords.parts(row: mix),
            let text = VolumeWords.sentence(perWeek: perWeek, parts: found.parts, weeks: found.weeks)
        else { return rows.map { MemorySentence(key: $0.key, text: RowWords.sentence($0)) } }
        let first = rows.firstIndex { $0.key == volume.key || $0.key == mix.key }
        return rows.enumerated().compactMap { index, row in
            if row.key == volume.key || row.key == mix.key {
                return index == first ? MemorySentence(key: volume.key, text: text, alsoStops: [mix.key]) : nil
            }
            return MemorySentence(key: row.key, text: RowWords.sentence(row))
        }
    }

    /// The brief's lines as sentences, before there is a table. Workouts a week, the mix and the last weeks' counts
    /// are one sentence, in the place of the first of them.
    static func briefSentences(_ lines: [MemoryBrief.Line], thin: String) -> [MemorySentence] {
        let volumeIds: Set<String> = ["workouts_per_week", "mix", "recent_weeks"]
        let volume = lines.filter { volumeIds.contains($0.id) }
        let perWeek = volume.first { $0.id == "workouts_per_week" }.flatMap { VolumeWords.perWeek(briefText: $0.text) }
        let parts = volume.first { $0.id == "mix" }.flatMap { VolumeWords.parts(briefText: $0.text) } ?? []
        let together = volume.count > 1 ? VolumeWords.sentence(perWeek: perWeek, parts: parts, weeks: 4) : nil
        var said = false
        return lines.compactMap { line in
            guard let together, volumeIds.contains(line.id) else {
                return MemorySentence(key: line.key, text: line.id == "thin" ? thin : line.sentence)
            }
            guard !said else { return nil }
            said = true
            let keys = volume.compactMap(\.key)
            return MemorySentence(key: keys.first, text: together, alsoStops: Array(keys.dropFirst()))
        }
    }

    /// The thin-history line, with the same count of days as Today gives.
    var thinMemoryWords: String {
        let days = historyDepth.days
        return days == 1
            ? String(localized: "I have 1 day of your workouts so far. Two weeks in, this fills up.")
            : String(localized: "I have \(days) days of your workouts so far. Two weeks in, this fills up.")
    }

    /// What an empty group says.
    func memoryEmptyWords(_ group: MemoryBrief.Group) -> String {
        if memoryState.everythingForgotten { return String(localized: "I’m not remembering this.") }
        return group == .routine
            ? String(localized: "Nothing here. I learn this from your workouts.")
            : String(localized: "Nothing here. I need a few nights of sleep and resting heart rate.")
    }
}

// MARK: Today

extension AppModel {
    /// Today's suggestion lines beyond the one said at the top (`except`) and those already past. When every open
    /// suggestion is the same thing on different days, the picture and "Add all" already say it, so there are none.
    func otherSuggestionGroups(except: WeekPlan.Session?) -> [SuggestionGroup] {
        let open = openSuggestions.filter { $0.id != except?.id && ($0.after?.start ?? .distantPast) > now }
        let kinds = SuggestionGroup.groups(openSuggestions, calendar: calendar).count
        return kinds > 1 ? SuggestionGroup.groups(open, calendar: calendar) : []
    }

    /// The older "Not now" lines whose session is still in the week, one for each answer, by key; the last one has its
    /// own line on Today.
    var olderStopNotes: [StopNote] {
        let notes = (weekPlan?.sessions ?? []).compactMap { stopNote(for: $0) }.filter { $0.answerKey != lastDecline?.answerKey }
        return Set(notes.map(\.answerKey)).sorted().compactMap { key in
            notes.first { $0.answerKey == key }.map { StopNote(text: $0.text, answerKey: $0.answerKey) }
        }
    }

    /// The suggestion card's chips: what the suggestion stands on, at most `Basis.mostOnCard` of them.
    func cardChips(for session: WeekPlan.Session) -> [Basis] {
        Array(Basis.chips(bases(for: session), for: session).prefix(Basis.mostOnCard))
    }

    /// How a session on the plan is drawn in the week's picture.
    func blockKind(_ item: PlanItem) -> WeekPicture.Block.Kind {
        completion(for: item) != nil ? .done : isMissed(item) ? .missed : .added
    }

    /// The week's picture's sessions on the plan and how many are done, for the sentence beside the buddy.
    var weekCounts: (planned: Int, done: Int) {
        WeekPicture.counts(plan: plan, state: blockKind, now: now, calendar: calendar)
    }

    /// "Add all" under the week's picture: with the AI connected, and more than one suggestion to add.
    var offersAddAll: Bool { aiConnected && openSuggestions.count > 1 }

    /// Whether a run is on the plan, which is when Today asks about running shoes.
    var hasRunOnPlan: Bool { plan.contains { $0.slot.activityType == "Running" } }
}

extension SuggestionGroup {
    /// Whether the group holds more than one session: it then shows its days and counts them on its buttons.
    var isSeveral: Bool { sessions.count > 1 }
    /// "Add 3", or "Add" for one.
    var addLabel: String { isSeveral ? String(localized: "Add \(sessions.count)") : String(localized: "Add") }
    /// "Not now, all 3", or "Not now" for one.
    var notNowLabel: String { isSeveral ? String(localized: "Not now, all \(sessions.count)") : String(localized: "Not now") }
    var addHint: String {
        sessions.count == 1 ? String(localized: "Adds it to your plan and calendar") : String(localized: "Adds them to your plan and calendar")
    }
}

extension Basis {
    /// The suggestion card shows this many chips at most; the rest are under "Why".
    static let mostOnCard = 2
}

extension CalendarResult {
    /// The proposed blocks other than the one the card leads with.
    func otherProposals(than lead: PreviewBlock?) -> [PreviewBlock] {
        proposed.filter { $0.id != lead?.id }
    }
}

extension RainSnacks {
    /// "3 breaks of 10 minutes at 1:00 PM, 3:00 PM, 5:00 PM, to stand in for a walk. …", under the rain card's question.
    var offerDetail: String {
        let clocks = blocks.map { $0.start.clock }.joined(separator: ", ")
        return String(localized: "\(blocks.count) breaks of \(minutes) minutes at \(clocks), to stand in for a walk. Your strength session stays as it is.")
    }
}

extension AppModel {
    /// When a short break of `minutes` that started at `start` ends.
    nonisolated static func breakEnd(from start: Date, minutes: Int) -> Date {
        start.addingTimeInterval(TimeInterval(minutes) * ClockUnits.minute)
    }
}

// MARK: The week table's network

extension AppModel {
    /// The week table says it is offline: the last load stood on the rules' content because the AI couldn't be
    /// reached, or the phone has no network.
    func weekIsOffline(online: Bool) -> Bool {
        homeWeekLoad == .offline || !online
    }

    /// Whether the week table works the week out again: the phone just came back online (not when the table opens,
    /// which loads it anyway) and the week isn't already being worked out.
    func reloadsWeek(wasOnline: Bool?, online: Bool) -> Bool {
        wasOnline == false && online && homeWeekLoad != .loading
    }
}

// MARK: Settings

extension AppModel {

    /// The models to pick from: those the service lists (or the suggested ones), and the one chosen now even when it isn't
    /// listed, that match what was typed in the search. A name typed in full that isn't listed can be used as it is.
    nonisolated static func modelChoices(_ listed: [String], keeping chosen: String, matching search: String = "") -> [String] {
        let typed = search.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = chosen.isEmpty || listed.contains(chosen) ? listed : [chosen] + listed
        return typed.isEmpty ? all : all.filter { $0.localizedCaseInsensitiveContains(typed) }
    }

    /// Whether Evergreen may read where the phone is, asked of the injected location (not the device's directly).
    var locationAllowed: Bool {
        deviceLocation(Self.farAccuracyMetres).permission == .allowed
    }
}
