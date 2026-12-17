import Foundation
import Testing

@testable import Evergreen

/// Repeats are said once: like sessions and like memories become one item
/// with its days, and a chip never repeats its sentence.
@MainActor
struct GroupingTests {
    static var calendar: Calendar { BasisTests.calendar }

    /// A session on November `day` 2026 (the 23rd is a Monday).
    static func session(_ id: String, _ type: String, day: Int, hour: Int, minutes: Int = 40, reason: String, basedOn: [String] = []) -> WeekPlan.Session {
        let start = BasisTests.at(day, hour)
        return WeekPlan.Session(
            id: id, kind: "addWorkout", title: type, after: Slot(start: start, end: start.addingTimeInterval(Double(minutes) * 60), activityType: type),
            reason: reason, basedOn: basedOn)
    }

    static let week: [WeekPlan.Session] = [
        session("tue", "Running", day: 24, hour: 7, reason: "Your usual Tuesday 7 AM run."),
        session("yoga", "Yoga", day: 26, hour: 12, minutes: 27, reason: "Kept short so this week stays close to your normal."),
        session("mon", "Running", day: 23, hour: 7, reason: "Your usual Monday 7 AM run."),
        session("wed", "Running", day: 25, hour: 7, reason: "Your usual Wednesday 7 AM run."),
        session("long", "Running", day: 29, hour: 7, minutes: 90, reason: "Your usual Sunday 7 AM run. It is your longest run of the week."),
        session("fri-late", "Running", day: 27, hour: 18, reason: "Your usual Friday 6 PM run."),
    ]

    @Test func likeSessionsOnDifferentDaysAreOneItemWithItsDays() {
        let groups = SuggestionGroup.groups(Self.week, calendar: Self.calendar)
        // Three weekday 7 AM runs are one item; the yoga, the evening run and the long run really differ.
        #expect(groups.map { $0.sessions.map(\.id) } == [["mon", "tue", "wed"], ["yoga"], ["fri-late"], ["long"]])
        #expect(groups[safe: 0]?.weekdays(Self.calendar) == [0, 1, 2])
        #expect(groups[safe: 0]?.sentence(Self.calendar) == "Your usual 7 AM run, 40 minutes.")
        #expect(groups[safe: 1]?.sentence(Self.calendar) == "Yoga, Thursday at noon. 27 minutes. Kept short so this week stays close to your normal.")
        #expect(groups[safe: 2]?.sentence(Self.calendar) == "Run, Friday at 6 PM. 40 minutes, as usual.")
        #expect(groups[safe: 3]?.sentence(Self.calendar) == "Long run, Sunday at 7 AM. 90 minutes, as usual. It is your longest run of the week.")
    }

    @Test func noTwoItemsNextToEachOtherDifferOnlyByTheirWeekday() {
        // Whatever the week, once grouped no neighbouring lines read the same apart from the day.
        let weeks = [
            Self.week, Array(Self.week.prefix(1)), [],
            (23...29).map { Self.session("d\($0)", "Running", day: $0, hour: 7, reason: "Your usual \(DayDots.names[($0 - 23) % 7]) 7 AM run.") },
        ]
        for sessions in weeks {
            let lines = SuggestionGroup.groups(sessions, calendar: Self.calendar).map { SuggestionGroup.withoutWeekday($0.sentence(Self.calendar)) }
            for (line, next) in zip(lines, lines.dropFirst()) { #expect(line != next, "\(line)") }
            #expect(Set(lines).count == lines.count)
        }
        // A whole week of the same run is one line.
        #expect(SuggestionGroup.groups(weeks[3], calendar: Self.calendar).count == 1)
    }

    @Test func theStatementIsASentenceAndTheReasonIsNotSaidTwice() {
        let monday = Self.week[2]
        #expect(SuggestionWords.statement(monday, calendar: Self.calendar) == "Run, Monday at 7 AM.")
        #expect(SuggestionWords.detail(monday) == "40 minutes, as usual.")
        #expect(
            SuggestionWords.at(BasisTests.at(23, 7, 30), Self.calendar) == "at 7:30 AM" && SuggestionWords.at(BasisTests.at(23, 18), Self.calendar) == "at 6 PM"
        )
        for text in [SuggestionWords.statement(monday, calendar: Self.calendar), SuggestionWords.detail(monday)]
            + SuggestionGroup.groups(Self.week, calendar: Self.calendar).map({ $0.sentence(Self.calendar) })
        {
            #expect(!text.contains("·"), "\(text)")
        }
    }

    @Test func aChipStaysOnlyWhenItAddsWhatTheSentenceDoesNotSay() {
        let usual = Basis(id: "k1", source: .health, text: "You usually run Monday around 7 AM.", detail: "", key: "k1", isUsualTime: true)
        let load = Basis(id: "k3", source: .health, text: "This week’s training is 14% above your usual.", detail: "", key: "k3")
        let gap = Basis(id: "free", source: .calendar, text: "Between your 9 AM and 1 PM meetings", detail: "", key: nil)
        // "As usual" is already said, so the usual-time chip goes; the number and the calendar gap stay.
        #expect(Basis.chips([usual, load, gap], for: Self.week[2]).map(\.id) == ["k3", "free"])
        // A session whose sentence doesn't say it keeps the chip.
        #expect(Basis.chips([usual, load], for: Self.week[1]).map(\.id) == ["k1", "k3"])
    }

    @Test func usualTimesOnDifferentDaysAreOnePatternAndBodyNumbersAreFigures() {
        func slot(_ key: String, _ activity: String, _ weekday: Int, _ hour: Int) -> MemoryRow {
            PlanFakes.row(
                key, statement: "x",
                data: [
                    "activity": .string(activity), "weekday": .number(Double(weekday)), "hour": .number(Double(hour)), "minutes": 40, "weeksSeen": 4,
                    "weeksTotal": 4,
                ])
        }
        var stopped = slot("r-sat", "run", 5, 7)
        stopped.state = "rejected"
        let rows = [
            slot("r-mon", "run", 0, 7), slot("r-wed", "run", 2, 7), slot("r-sun", "long_run", 6, 7), slot("y-thu", "yoga", 3, 18), stopped,
            PlanFakes.row("sleep", kind: "sleep", statement: "x", data: ["hours7d": 8.6, "hours28d": 7.2]),
            PlanFakes.row("hr", kind: "resting_hr", statement: "x", data: ["bpm7d": 49, "bpm28d": 51]),
            PlanFakes.load,
            PlanFakes.row("mix", kind: "mix", statement: "Workouts by activity: running 20, yoga 2.", data: ["byActivity": ["run": 20]]),
        ]
        let split = MemoryPattern.split(rows)
        // The morning runs (a long run is a run) are one line with three days; the stopped Saturday isn't among them.
        #expect(split.patterns.map(\.sentence) == ["You usually run at 7 AM.", "You usually do yoga at 6 PM."])
        #expect(split.patterns[safe: 0]?.days == [0: "r-mon", 2: "r-wed", 6: "r-sun"])
        #expect(split.others.map(\.key) == ["sleep", "hr", "k3", "mix"])

        // Before there is a table, the brief's lines for the same run on three days are one line too.
        let lines =
            ["Mon", "Wed", "Sun"].map {
                MemoryBrief.Line(group: .routine, id: "usual_time", key: "run-\($0)", text: "Running \($0) 7 AM (4 of the last 4 weeks).")
            } + [MemoryBrief.Line(group: .routine, id: "workouts_per_week", key: "volume", text: "Workouts: 3 a week.")]
        let early = MemoryPattern.split(lines)
        #expect(early.patterns.map(\.sentence) == ["You usually run at 7 AM."])
        #expect(early.patterns.first?.days == [0: "run-Mon", 2: "run-Wed", 6: "run-Sun"])
        #expect(early.others.map(\.key) == ["volume"])

        let figures = BodyFigure.figures(rows)
        #expect(figures.count == 3)
        #expect(
            figures.map(\.value) == ["8.6 h", "49 bpm", "+14%"]
                && figures.map(\.caption) == ["Sleep a night, usually 7.2 h", "Resting heart rate, usually 51", "Training against your usual"])
        // A row whose numbers can't be read gives no figure.
        #expect(BodyFigure.figures([PlanFakes.row("sleep", kind: "sleep", statement: "x", data: [:])]).isEmpty)
    }

    @Test func thePictureHasSevenDaysWithAddedAndSuggestedBlocksInTimeOrder() {
        let now = BasisTests.at(23, 6)
        let added = PlanItem(id: "p1", slot: Slot(start: BasisTests.at(23, 18), end: BasisTests.at(23, 19), activityType: "Yoga"))
        let days = WeekPicture.days(plan: [added], suggestions: Self.week, state: { _ in .added }, now: now, calendar: Self.calendar)
        #expect(days.count == 7)
        #expect(days[safe: 0]?.map(\.id) == ["mon", "p1"] && days[safe: 0]?.map(\.kind) == [.suggested, .added])
        #expect(days[safe: 0]?.map(\.time) == ["7 AM", "6 PM"] && days[safe: 0]?.map(\.title) == ["Run", "Yoga"])
        #expect(days[safe: 5]?.isEmpty == true && days[safe: 6]?.map(\.id) == ["long"])
    }

    @Test func longestIsSaidOnlyWhenItIsStrictlyTheLongest() {
        let reason = "Your usual Sunday 7 AM run. It is your longest run of the week."
        // 40 minutes among 40-minute runs is not the longest; 90 among 40s is.
        #expect(Superlatives.checked(reason, minutes: 40, others: [40, 40, 40]) == "Your usual Sunday 7 AM run.")
        #expect(Superlatives.checked(reason, minutes: 90, others: [40, 40]) == reason)
        #expect(Superlatives.checked(reason, minutes: 40, others: []) == "Your usual Sunday 7 AM run.")
        #expect(Superlatives.checked("The shortest and easiest day.", minutes: 20, others: [20, 45]) == "")
        #expect(Superlatives.checked("Your easiest day.", minutes: 20, others: [30, 45]) == "Your easiest day.")
        #expect(
            Superlatives.checked("Kept short so this week stays close to your normal.", minutes: 27, others: [27])
                == "Kept short so this week stays close to your normal.")

        // The week the app shows has the claim taken out where it isn't true.
        func session(_ day: String, _ minutes: Int, _ reason: String) -> PlanSession { PlanFakes.session(day, "07:00", .run, minutes, reason: reason) }
        let flat = WeekPlan(
            PlanAgent.Week(sessions: [session("2026-11-23", 40, "Your usual Monday 7 AM run."), session("2026-11-29", 40, reason)], source: .rules))
        #expect(flat.sessions.map(\.reason) == ["Your usual Monday 7 AM run.", "Your usual Sunday 7 AM run."])
        let real = WeekPlan(
            PlanAgent.Week(sessions: [session("2026-11-23", 40, "Your usual Monday 7 AM run."), session("2026-11-29", 90, reason)], source: .rules))
        #expect(real.sessions.last?.reason == reason)
    }

    @Test func eventsAreBarsAtTheirHoursWithinTheDay() {
        let day = BasisTests.at(23, 6)
        func spans(_ from: Date, _ to: Date) -> [ClosedRange<Double>] { WeekBusyStrip.spans([Busy(start: from, end: to)], on: day, calendar: Self.calendar) }
        // 7:00 to 22:00 is fifteen hours: 10:00 to 13:00 is from a fifth to two fifths of them.
        #expect(spans(BasisTests.at(23, 10), BasisTests.at(23, 13)) == [0.2...0.4])
        // An event that began the day before fills the day to its end; one at night or on another day isn't drawn.
        #expect(spans(BasisTests.at(22, 20), BasisTests.at(23, 10)) == [0.0...0.2])
        #expect(spans(BasisTests.at(23, 5), BasisTests.at(23, 6)).isEmpty && spans(BasisTests.at(24, 10), BasisTests.at(24, 11)).isEmpty)
    }

    @Test func theTimeMostBlocksShareIsSaidOnce() {
        func block(_ id: String, _ time: String) -> WeekPicture.Block { .init(id: id, kind: .suggested, title: "Run", time: time, start: Date()) }
        #expect(WeekPicture.commonTime([[block("a", "7 AM")], [block("b", "7 AM"), block("c", "6 PM")], []]) == "7 AM")
        #expect(WeekPicture.commonTime([[block("a", "7 AM")], [block("c", "6 PM")]]) == nil)
        #expect(
            SuggestionWords.time(BasisTests.at(23, 12), Self.calendar) == "noon" && SuggestionWords.time(BasisTests.at(23, 0, 15), Self.calendar) == "12:15 AM")
    }

    // MARK: Today's statement, picture and count tell one story

    /// Sunday November 22 2026, 9:41 in the morning: the day of the README's Today screenshot.
    static let sunday = BasisTests.at(22, 9, 41)

    /// The statement's weekday is the column the picture draws the session in, in any time zone: both read the model's
    /// calendar, never the device's.
    @Test(arguments: ["America/Los_Angeles", "Pacific/Kiritimati", "Pacific/Pago_Pago", "Asia/Kolkata"])
    func theStatementsDayIsTheColumnThePictureDrawsItIn(zone: String) throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: zone))
        calendar.locale = .current  // a calendar without a locale names days "Tue", the statement says "Tuesday"
        let names = calendar.weekdaySymbols
        for session in Self.week {
            let start = try #require(session.after?.start)
            let days = WeekPicture.days(plan: [], suggestions: [session], state: { _ in .added }, now: Self.sunday, calendar: calendar)
            guard let column = days.firstIndex(where: { !$0.isEmpty }) else { continue }  // past the seventh day
            let first = WeekPicture.firstDay(now: Self.sunday, calendar: calendar)
            let day = try #require(calendar.date(byAdding: .day, value: column, to: first))
            let name = names[calendar.component(.weekday, from: day) - 1]
            #expect(SuggestionWords.statement(session, calendar: calendar).contains(", \(name) at "), "\(zone) \(start)")
            #expect(
                WeekPicture.letters(now: Self.sunday, calendar: calendar)[column]
                    == String(calendar.veryShortWeekdaySymbols[calendar.component(.weekday, from: day) - 1]))
        }
    }

    /// The letters start on the same day as the blocks: today, from the clock, not from a day kept elsewhere.
    @Test func theLettersStartOnTheDayTheBlocksStart() {
        #expect(WeekPicture.letters(now: Self.sunday, calendar: Self.calendar) == ["S", "M", "T", "W", "T", "F", "S"])
        #expect(WeekPicture.letters(now: BasisTests.at(23, 0, 5), calendar: Self.calendar).first == "M")
    }

    /// "This week" counts the solid blocks the picture draws: the sessions on the plan from today through the sixth day
    /// after it. Yesterday's, one past the picture and the dashed suggestions are not counted.
    @Test func theWeekCountIsTheSolidBlocksInThePicture() {
        func item(_ id: String, day: Int) -> PlanItem {
            PlanItem(id: id, slot: Slot(start: BasisTests.at(day, 7), end: BasisTests.at(day, 7, 40), activityType: "Running"))
        }
        // The screenshot's week: Monday's run added, nothing done; yesterday's and one eight days on also on the plan.
        let plan = [item("sat", day: 21), item("mon", day: 23), item("next-mon", day: 30)]
        let state: (PlanItem) -> WeekPicture.Block.Kind = { _ in .added }
        let counts = WeekPicture.counts(plan: plan, state: state, now: Self.sunday, calendar: Self.calendar)
        #expect(counts.planned == 1 && counts.done == 0)
        let solid = WeekPicture.days(plan: plan, suggestions: Self.week, state: state, now: Self.sunday, calendar: Self.calendar)
            .flatMap(\.self).filter { $0.kind != .suggested }.count
        #expect(counts.planned == solid)
        #expect(WeekGuide.weekLine(planned: counts.planned, done: counts.done) == "This week: 1 planned, 0 done. Let’s grow.")
        // A done session counts once, as done.
        let done = WeekPicture.counts(
            plan: plan + [item("sun", day: 22)], state: { $0.id == "sun" ? .done : .added }, now: Self.sunday, calendar: Self.calendar)
        #expect(done.planned == 2 && done.done == 1)
        #expect(WeekGuide.weekLine(planned: 2, done: 1) == "This week: 2 planned, 1 done. Growing nicely!")
    }
}
