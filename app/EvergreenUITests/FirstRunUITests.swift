import XCTest

/// A first run from end to end: the tour, the permissions, how you train, what was noticed, and the first "Add to plan".
/// On the `runner` seed (four weeks of morning runs), with every permission answered yes and no system prompt.
final class FirstRunUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testFromTheTourToTheFirstWorkoutOnThePlan() throws {
        let app = UITestApp.launch(seed: "runner", extra: ["-uiScreen", "onboarding", "-uiFakePermissions", "-reduceMotion"])
        goThroughTheTour(app)
        setUp(app)

        let add = app.buttons["top.add"]
        XCTAssertTrue(add.waitForExistence(timeout: UITestApp.wait * 2), "Today opens with a suggestion")
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'plan.row.'"))
        let before = rows.count
        XCTAssertTrue(UITestApp.reveal(add, in: app))
        add.tap()
        // "Undo" stays for a few seconds; the workout's own row stays for good.
        let added = app.buttons["top.undo"].waitForExistence(timeout: UITestApp.wait) || rows.count > before
        XCTAssertTrue(added, "The first workout is on the plan")
    }

    @MainActor
    private func goThroughTheTour(_ app: XCUIApplication) {
        let next = app.buttons["tour.next"]
        let start = app.buttons["tour.start"]
        XCTAssertTrue(next.waitForExistence(timeout: UITestApp.wait * 2), "The tour opens first")
        // Four pages: three "Next", then "Set up my plan".
        for _ in 0..<3 { next.tap() }
        XCTAssertTrue(start.waitForExistence(timeout: UITestApp.wait))
        start.tap()
    }

    @MainActor
    private func setUp(_ app: XCUIApplication) {
        XCTAssertTrue(app.descendants(matching: .any)["setup.progress"].waitForExistence(timeout: UITestApp.wait))
        for permission in ["calendar", "health", "notifications"] {
            let allow = app.buttons["permissions.allow.\(permission)"]
            if allow.waitForExistence(timeout: UITestApp.shortWait) { allow.tap() }
        }
        app.buttons["permissions.ready"].tap()

        let elsewhere = app.buttons["Somewhere else"]
        XCTAssertTrue(elsewhere.waitForExistence(timeout: UITestApp.wait), "How you train comes next")
        elsewhere.tap()
        app.buttons["howYouTrain.continue"].tap()

        let seeMyWeek = app.buttons["noticed.seeMyWeek"]
        XCTAssertTrue(seeMyWeek.waitForExistence(timeout: UITestApp.wait))
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: seeMyWeek)
        wait(for: [ready], timeout: UITestApp.wait)
        seeMyWeek.tap()
        XCTAssertTrue(seeMyWeek.waitForNonExistence(timeout: UITestApp.wait), "Setup is over")
    }
}
