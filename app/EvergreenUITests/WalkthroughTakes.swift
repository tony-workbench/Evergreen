import XCTest

/// The takes behind docs/demo.mp4, one test each, for scripts/walkthrough/record.sh to film on an iPhone. Every tap is
/// done at the pace of someone watching, and named "TAP x y" in the result, so the film can show where it went. Left out
/// of a normal test run. Each take starts on a seed (Background/UITestSeed.swift): made-up data, nothing kept.
final class WalkthroughTakes: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipUnless(ProcessInfo.processInfo.environment["WALKTHROUGH"] == "1", "Only for scripts/walkthrough/record.sh")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Suggested, why, added; then a meeting lands on it, a yes moves it, and Undo takes that back.
    @MainActor
    func testMeeting() throws {
        let app = launch("landing")
        look(app.buttons["top.add"], for: 3)
        try tap(app.buttons["top.why"], in: app)
        look(app.buttons["why.done"], for: 4)
        try tap(app.buttons["why.done"], in: app)
        look(app.buttons["top.add"], for: 1.5)
        try tap(app.buttons["top.add"], in: app)
        look(app.buttons["clash.move"], for: 5)
        try tap(app.buttons["clash.move"], in: app)
        look(app.buttons["Undo"].firstMatch, for: 5)
        try tap(app.buttons["Undo"].firstMatch, in: app)
        rest(4)
    }

    /// Rain on tomorrow's run, moved to the dry hour.
    @MainActor
    func testRain() throws {
        let app = launch("rain")
        look(app.buttons["rain.move"], for: 4)
        try tap(app.buttons["rain.move"], in: app)
        rest(5)
    }

    /// The same rain, and the gyms nearby.
    @MainActor
    func testIndoors() throws {
        let app = launch("rain")
        look(app.buttons["rain.indoors"], for: 2)
        try tap(app.buttons["rain.indoors"], in: app)
        rest(5)
    }

    /// A typed sentence, its preview, and Confirm.
    @MainActor
    func testAsk() throws {
        let app = launch("runner")
        look(app.buttons["top.add"], for: 2)
        ask("Find me 45 minutes to run tonight", in: app)
        look(app.buttons["placement.confirm"], for: 5)
        try tap(app.buttons["placement.confirm"], in: app)
        rest(5)
    }

    /// A day at home: the first movement, a set, the rest, and on to the end.
    @MainActor
    func testHome() throws {
        let app = launch("home")
        // The offer of short breaks for the rain goes first, so that Today shows the workout.
        let breaks = app.buttons["Not now"].firstMatch
        XCTAssertTrue(breaks.waitForExistence(timeout: UITestApp.wait))
        breaks.tap()
        look(app.buttons["today.start"], for: 5)
        mark(app.buttons["today.start"])
        rest(3)
        if app.buttons["workout.yesICan"].exists { try tap(app.buttons["workout.yesICan"], in: app) }
        look(app.buttons["workout.doneWithSet"], for: 3)
        try tap(app.buttons["workout.doneWithSet"], in: app)
        look(app.buttons["workout.skipRest"], for: 6)
        try tap(app.buttons["workout.skipRest"], in: app)
        look(app.buttons["workout.doneWithSet"], for: 2)
        let finish = UITestApp.doEverySet(app)
        look(finish, for: 4)
        try tap(finish, in: app)
        rest(3)
    }

    /// What it remembers, a day tapped off, and forgetting everything, asked in a sentence.
    @MainActor
    func testMemory() throws {
        let app = launch("runner", extra: ["-uiScreen", "memory"])
        rest(6)
        let day = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sunday. Stop'")).firstMatch
        try tap(day, in: app)
        rest(4)
        app.buttons["Done"].firstMatch.tap()
        rest(1)
        ask("Forget everything", in: app)
        look(app.buttons["memoryConfirm.forget"], for: 4)
        try tap(app.buttons["memoryConfirm.forget"], in: app)
        rest(5)
    }

    // MARK: Pace

    /// Types a sentence word by word and sends it.
    @MainActor
    private func ask(_ sentence: String, in app: XCUIApplication) {
        mark(app.descendants(matching: .any)["ask.field"])
        rest(1)
        for (index, word) in sentence.split(separator: " ").enumerated() { app.typeText(index == 0 ? "\(word)" : " \(word)") }
        rest(1)
        mark(app.buttons["ask.send"])
    }

    /// A seeded launch near 10 in the morning wherever the phone is, in light colours, at the standard text size and with no
    /// date on the page.
    @MainActor
    private func launch(_ seed: String, extra: [String] = []) -> XCUIApplication {
        UITestApp.launch(
            seed: seed, textSize: "UICTContentSizeCategoryL", locale: "en_US", nearTen: true, extra: ["-uiLight", "-uiNoDate", "-uiCalendar"] + extra)
    }

    @MainActor
    private func look(_ element: XCUIElement, for seconds: TimeInterval) {
        XCTAssertTrue(element.waitForExistence(timeout: UITestApp.wait))
        rest(seconds)
    }

    @MainActor
    private func rest(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// Taps an element once it is on screen and clear of the bar at the bottom.
    @MainActor
    private func tap(_ element: XCUIElement, in app: XCUIApplication) throws {
        XCTAssertTrue(UITestApp.reveal(element, in: app))
        mark(element)
    }

    /// Taps the middle of an element and notes where, in points from the top left of the screen.
    @MainActor
    private func mark(_ element: XCUIElement) {
        let frame = element.frame
        XCTContext.runActivity(named: "TAP \(Int(frame.midX)) \(Int(frame.midY)) \(element.identifier)") { _ in element.tap() }
    }
}
