import XCTest

/// The key paths end to end (plugin mobile-testing: critical journeys): Today → Start → every set → Finish; skipping
/// today and taking it back; picking a time in the week table; My rules saying what is wrong. Needs a simulator.
final class KeyPathUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testStartDoEverySetAndFinish() throws {
        let app = UITestApp.launch()
        // The offer of short breaks for the rain goes first, so that Today shows its suggestion.
        let breaks = app.buttons["Not now"].firstMatch
        XCTAssertTrue(breaks.waitForExistence(timeout: UITestApp.wait))
        breaks.tap()
        XCTAssertTrue(app.buttons["top.add"].waitForExistence(timeout: UITestApp.wait))
        let headline = app.staticTexts["scene.headline"].firstMatch
        let todays = headline.label
        try UITestApp.startButton(app).tap()
        XCTAssertTrue(
            app.staticTexts["workout.movementName"].waitForExistence(timeout: UITestApp.wait)
                || app.buttons["workout.yesICan"].waitForExistence(timeout: UITestApp.wait))
        let finish = UITestApp.doEverySet(app)
        XCTAssertTrue(finish.waitForExistence(timeout: UITestApp.wait), "Every set done should end on the finish page")
        finish.tap()
        XCTAssertTrue(app.buttons["top.add"].waitForExistence(timeout: UITestApp.wait))
        XCTAssertTrue(todays.hasPrefix("Strength") && headline.label.hasPrefix("Strength"), "Both are home workouts")
        XCTAssertNotEqual(headline.label, todays, "Today's strength is done, so the next day's is suggested")
        XCTAssertTrue(UITestApp.reveal(app.staticTexts["today.done"], in: app), "Today should say the workout is done")
        XCTAssertFalse(app.buttons["today.start"].exists, "Start goes once the workout is done")
    }

    @MainActor
    func testTooHardSaysWhatItDid() throws {
        let app = UITestApp.launch()
        try UITestApp.startButton(app).tap()
        if app.buttons["workout.yesICan"].waitForExistence(timeout: UITestApp.wait) { app.buttons["workout.yesICan"].tap() }
        let tooHard = app.buttons["workout.tooHard"]
        XCTAssertTrue(tooHard.waitForExistence(timeout: UITestApp.wait))
        tooHard.tap()
        XCTAssertTrue(app.staticTexts["workout.note"].waitForExistence(timeout: UITestApp.wait), "Too hard says what it changed")
    }

    @MainActor
    func testSkipTodayAndTakeItBack() throws {
        let app = UITestApp.launch()
        _ = try UITestApp.startButton(app)
        let notNow = app.buttons["today.notNow"]
        XCTAssertTrue(UITestApp.reveal(notNow, in: app), "Today's row offers Not now")
        notNow.tap()
        let notToday = app.buttons["Not today"]
        XCTAssertTrue(notToday.waitForExistence(timeout: UITestApp.wait))
        notToday.tap()
        let back = app.buttons["today.unskip"]
        XCTAssertTrue(UITestApp.reveal(back, in: app), "A skipped day offers to train after all")
        XCTAssertFalse(app.buttons["today.start"].exists, "A skipped day has nothing to start")
        back.tap()
        XCTAssertTrue(app.buttons["today.start"].waitForExistence(timeout: UITestApp.wait), "Taking the skip back brings Start back")
    }

    @MainActor
    func testPickATimeInTheWeekTable() throws {
        let app = UITestApp.launch()
        let week = app.buttons["today.thisWeek"]
        XCTAssertTrue(week.waitForExistence(timeout: UITestApp.wait))
        week.tap()
        XCTAssertTrue(app.collectionViews["week.table"].waitForExistence(timeout: UITestApp.wait))
        let picker = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'week.pick.'")).firstMatch
        guard picker.waitForExistence(timeout: UITestApp.wait) else {
            throw XCTSkip("No day this week has more than one time to pick from at this hour.")
        }
        XCTAssertTrue(UITestApp.reveal(picker, in: app))
        picker.tap()
        let only = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Only at'")).firstMatch
        XCTAssertTrue(only.waitForExistence(timeout: UITestApp.wait))
        let label = only.label
        only.tap()
        XCTAssertTrue(app.staticTexts[label].waitForExistence(timeout: UITestApp.wait), "The day shows only the time picked")
    }

    /// A meeting on tomorrow's run: "Move" moves it, and Undo brings it back without the question.
    @MainActor
    func testAMeetingOnARunAsksAndAYesMovesIt() throws {
        let app = UITestApp.launch(seed: "clash")
        let move = app.buttons["clash.move"]
        XCTAssertTrue(UITestApp.reveal(move, in: app), "Today asks about the meeting")
        move.tap()
        let undo = app.buttons["Undo"].firstMatch
        XCTAssertTrue(UITestApp.reveal(undo, in: app), "The move can be taken back")
        XCTAssertFalse(move.exists)
        undo.tap()
        XCTAssertFalse(move.waitForExistence(timeout: UITestApp.shortWait), "Taken back is an answer: it isn't asked again")
    }

    @MainActor
    func testARunKeptOnAMeetingIsNotAskedAboutAgain() throws {
        let app = UITestApp.launch(seed: "clash")
        let keep = app.buttons["clash.keep"]
        XCTAssertTrue(UITestApp.reveal(keep, in: app), "Today asks about the meeting")
        keep.tap()
        XCTAssertTrue(keep.waitForNonExistence(timeout: UITestApp.wait), "The question goes once it is answered")
        XCTAssertFalse(app.buttons["Undo"].exists, "Nothing moved")
    }

    @MainActor
    func testMyRulesSaysWhatIsWrongAtOnce() throws {
        let app = UITestApp.launch()
        UITestApp.openMyRules(app)
        let latest = app.datePickers["rules.latestStart"]
        // The hours sit below the fold of the rules form; scroll until they are on screen.
        XCTAssertTrue(UITestApp.reveal(latest, in: app))
        latest.tap()
        // The seed's hours start at 12:00; a latest start of 09:00 crosses them.
        let hour = app.pickerWheels.element(boundBy: 0)
        XCTAssertTrue(hour.waitForExistence(timeout: UITestApp.wait))
        hour.adjust(toPickerWheelValue: "09")
        // Closes the time picker by tapping above it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        let problem = app.staticTexts.matching(identifier: "rules.problem").firstMatch
        XCTAssertTrue(problem.waitForExistence(timeout: UITestApp.wait), "The crossed hours are said beside them")
        XCTAssertFalse(app.buttons["rules.done"].isEnabled, "Done waits until the rules make sense")
    }
}
