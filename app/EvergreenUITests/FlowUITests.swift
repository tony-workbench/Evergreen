import XCTest

/// The flows a review asked to see on a simulator: the first-setup permissions, coming in from a reminder, the week
/// table going offline and back, and "What I noticed" with Reduce Motion. Each uses a debug launch argument
/// (Views/Debug/UITestArguments.swift), so no system prompt, real network or system setting is needed.
final class FlowUITests: XCTestCase {
    /// How long the phone counts as offline after the week table first asks (`-uiOfflineFor`).
    private static let offlineSeconds = 20

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: The AI service

    /// Any service and any model can be picked, the key field follows the service, and the old one stays in use until the check.
    @MainActor
    func testAnotherAIServiceAndAnyOfItsModelsCanBePicked() throws {
        let app = UITestApp.launch(extra: ["-uiScreen", "connect"])
        let service = app.buttons["ai.service"]
        XCTAssertTrue(service.waitForExistence(timeout: UITestApp.wait * 2))
        service.tap()
        let fal = app.buttons["FAL"]
        XCTAssertTrue(fal.waitForExistence(timeout: UITestApp.wait))
        keepPicture("ai-services")
        fal.tap()
        let key = app.secureTextFields["ai.key"]
        XCTAssertTrue(key.waitForExistence(timeout: UITestApp.wait))
        XCTAssertEqual(key.label, "FAL API key")
        XCTAssertTrue(app.buttons["Get a FAL key"].exists)
        XCTAssertFalse(app.buttons["ai.check"].isEnabled, "There is no key for FAL yet")
        keepPicture("ai-fal")
        try UITestApp.audit(app)

        app.buttons["ai.model"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: UITestApp.wait))
        keepPicture("ai-models")
        search.tap()
        search.typeText("someone/new-model")
        let use = app.buttons["model.useTyped"]
        XCTAssertTrue(use.waitForExistence(timeout: UITestApp.wait))
        use.tap()
        XCTAssertTrue(app.buttons["ai.model"].label.contains("someone/new-model"))

        service.tap()
        let custom = app.buttons["Custom"]
        XCTAssertTrue(custom.waitForExistence(timeout: UITestApp.wait))
        custom.tap()
        XCTAssertTrue(app.textFields["ai.address"].waitForExistence(timeout: UITestApp.wait))
        XCTAssertFalse(app.buttons["connect.getKey"].exists, "A custom service has no page to get a key from")
        keepPicture("ai-custom")
    }

    // MARK: The first open

    /// The tour's four pages turn with Next and Back, wait for the person, pass the audit in light and dark, and lead to
    /// the setup pages, which say how many there are.
    @MainActor
    func testTheTourWaitsTurnsAndLeadsToSetup() throws {
        let before = XCUIDevice.shared.appearance
        addTeardownBlock { @MainActor in XCUIDevice.shared.appearance = before }
        for appearance in [XCUIDevice.Appearance.light, .dark] {
            XCUIDevice.shared.appearance = appearance
            let app = UITestApp.launch(extra: ["-uiScreen", "onboarding"])
            let next = app.buttons["tour.next"]
            let line = app.staticTexts["tour.line"]
            let back = app.buttons["tour.back"]
            XCTAssertTrue(next.waitForExistence(timeout: UITestApp.wait * 2))
            XCTAssertFalse(back.exists, "The first page has nothing before it")
            var said: [String] = []
            while said.count < 4 {
                // Long enough for the page's example to have played.
                _ = app.buttons["no such button"].waitForExistence(timeout: 4)
                XCTAssertFalse(said.contains(line.label), "Each page says something new")
                said.append(line.label)
                keepPicture("tour-\(appearance == .dark ? "dark" : "light")-\(said.count)")
                try UITestApp.audit(app, checksTextSize: false)
                if next.exists { next.tap() } else { break }
            }
            XCTAssertEqual(said.count, 4)
            back.tap()
            XCTAssertTrue(next.waitForExistence(timeout: UITestApp.wait))
            XCTAssertEqual(line.label, said[2], "Back shows the page before")
            next.tap()
            let start = app.buttons["tour.start"]
            XCTAssertTrue(start.waitForExistence(timeout: UITestApp.wait))
            start.tap()
            let progress = app.descendants(matching: .any)["setup.progress"]
            XCTAssertTrue(progress.waitForExistence(timeout: UITestApp.wait))
            XCTAssertTrue(progress.label.hasPrefix("Step 1 of "))
            keepPicture("setup-\(appearance == .dark ? "dark" : "light")")
        }
    }

    /// The examples answer to taps: a day takes a workout, a meeting on one asks to move it and Undo puts it back, and each answer shows
    /// what it does.
    @MainActor
    func testTheToursExamplesCanBePlayedWith() throws {
        let app = UITestApp.launch(extra: ["-uiScreen", "onboarding"])
        let next = app.buttons["tour.next"]
        XCTAssertTrue(next.waitForExistence(timeout: UITestApp.wait * 2))
        let sunday = app.buttons["tour.day.6"]
        sunday.tap()
        expect(sunday, "value", "Walk added")
        // Every further tap is another kind, until the day is free again.
        for value in ["Yoga added", "Ride added", "Swim added", "Run added", "Free"] {
            sunday.tap()
            expect(sunday, "value", value)
        }
        next.tap()
        let evening = app.descendants(matching: .any)["tour.evening"]
        XCTAssertTrue(evening.waitForExistence(timeout: UITestApp.wait))
        let undo = app.buttons["tour.answer.Undo"]
        let move = app.buttons["tour.answer.Move to 7 PM"]
        XCTAssertTrue(move.waitForExistence(timeout: UITestApp.wait), "The meeting has landed")
        // The run stays until the tap.
        XCTAssertFalse(undo.waitForExistence(timeout: 6), "Nothing moves by itself")
        expect(evening, "label", "Team sync at 6 PM, on top of your run.")
        move.tap()
        XCTAssertTrue(undo.waitForExistence(timeout: UITestApp.wait))
        expect(evening, "label", "Team sync at 6 PM. Run moved to 7 PM.")
        undo.tap()
        expect(evening, "label", "Run at 6 PM.")
        app.buttons["tour.answer.Add a meeting at 6 PM"].tap()
        XCTAssertTrue(move.waitForExistence(timeout: UITestApp.wait), "It asks again")
        next.tap()
        let workout = app.descendants(matching: .any)["tour.workout"]
        for (answer, result) in [("Go indoors", "At a gym nearby"), ("Keep", "Nothing changes"), ("Move", "Run, 2 PM")] {
            app.buttons["tour.answer.\(answer)"].tap()
            expect(workout, "label", result)
        }
        next.tap()
        app.buttons["tour.answer.Not now"].tap()
        expect(workout, "label", "Run, 12 PM")
        XCTAssertTrue(app.buttons["tour.start"].isHittable)
    }

    @MainActor
    private func expect(_ element: XCUIElement, _ key: String, _ words: String) {
        let seen = expectation(for: NSPredicate(format: "\(key) CONTAINS %@", words), evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [seen], timeout: UITestApp.wait), .completed, "\(words)")
    }

    @MainActor
    private func keepPicture(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    // MARK: Permissions

    /// Every row is there and its Allow answers; "Continue" closes the page. `-uiFakePermissions` answers yes with no
    /// system prompt; the monitor answers one anyway, should a real prompt come up on the next tap.
    @MainActor
    func testEveryPermissionRowCanBeAllowed() throws {
        answerSystemPrompts()
        let app = UITestApp.launch(extra: ["-uiScreen", "permissions", "-uiFakePermissions"])
        let any = app.descendants(matching: .any)
        for permission in ["calendar", "health", "notifications"] {
            XCTAssertTrue(any["permissions.row.\(permission)"].waitForExistence(timeout: UITestApp.wait), "\(permission) has a row")
            let allow = app.buttons["permissions.allow.\(permission)"]
            XCTAssertTrue(UITestApp.reveal(allow, in: app) && allow.isHittable, "\(permission) can be allowed")
            allow.tap()
            XCTAssertTrue(
                any["permissions.allowed.\(permission)"].waitForExistence(timeout: UITestApp.wait),
                "\(permission) says Allowed once answered")
        }
        XCTAssertTrue(any["permissions.row.google"].exists && app.buttons["google.connect"].exists, "Google Calendar can be connected beside them")
        let ready = app.buttons["permissions.ready"]
        XCTAssertTrue(ready.isHittable)
        ready.tap()
        XCTAssertTrue(ready.waitForNonExistence(timeout: UITestApp.wait), "Continue closes the page")
    }

    /// Says yes to a real system permission prompt, should one come up.
    @MainActor
    private func answerSystemPrompts() {
        addUIInterruptionMonitor(withDescription: "A system permission prompt") { alert in
            for answer in ["Allow", "Allow Full Access", "Continue", "OK"] where alert.buttons[answer].exists {
                alert.buttons[answer].tap()
                return true
            }
            return false
        }
    }

    // MARK: From a reminder

    /// "Start" on today's reminder opens the workout page.
    @MainActor
    func testTodaysReminderOpensTheWorkoutPage() throws {
        let app = UITestApp.launch(extra: ["-uiTestRoute", "session"])
        XCTAssertTrue(app.buttons["workout.close"].waitForExistence(timeout: UITestApp.wait * 2), "The workout page opens")
    }

    /// A reminder for another day opens the week table on that day.
    @MainActor
    func testAnotherDaysReminderOpensTheWeekOnThatDay() throws {
        let day = try UITestApp.anotherDayThisWeek(UITestApp.launch())
        let app = UITestApp.launch(extra: ["-uiTestRoute", "week:\(day)"])
        let any = app.descendants(matching: .any)
        XCTAssertTrue(any["week.preview.\(day)"].waitForExistence(timeout: UITestApp.wait * 2), "\(day) opens on its own")
        app.buttons["week.preview.done"].tap()
        XCTAssertTrue(any["week.table"].waitForExistence(timeout: UITestApp.wait), "The week table is under it")
    }

    // MARK: Offline, then online

    /// Offline, the week table says so; back online, the line goes and the week is worked out again.
    @MainActor
    func testTheWeekSaysOfflineThenReloadsOnline() throws {
        let app = UITestApp.launch(extra: ["-uiOfflineFor", "\(Self.offlineSeconds)"])
        let thisWeek = app.buttons["today.thisWeek"]
        XCTAssertTrue(thisWeek.waitForExistence(timeout: UITestApp.wait))
        thisWeek.tap()
        let any = app.descendants(matching: .any)
        let offline = any["offline.line"]
        XCTAssertTrue(offline.waitForExistence(timeout: UITestApp.wait), "Offline is said")
        XCTAssertTrue(
            offline.waitForNonExistence(timeout: TimeInterval(Self.offlineSeconds) + UITestApp.wait * 2),
            "Back online, the offline line goes")
        XCTAssertTrue(any["week.table"].waitForExistence(timeout: UITestApp.wait), "The week is worked out again")
        // Day rows of any kind: late on a Saturday every day left can be a rest day, which is not a button.
        let day = any.matching(
            NSPredicate(
                format: "identifier == %@ OR identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                "week.today", "week.day.", "week.rest.")
        ).firstMatch
        XCTAssertTrue(day.waitForExistence(timeout: UITestApp.wait), "with its days")
    }

    // MARK: Reduce Motion

    /// With Reduce Motion (`-reduceMotion`, the same switch as the system setting), the lines appear as soon as they are
    /// read, with no fade, and "See my week" can be tapped at once. XCUITest waits for animations to settle, so the short
    /// wait here is the check; the switch itself is unit-tested (ViewLogicTests).
    @MainActor
    func testNoticedLinesAppearAtOnceWithReduceMotion() throws {
        let app = UITestApp.launch(seed: "runner", extra: ["-uiScreen", "noticed", "-reduceMotion"])
        let any = app.descendants(matching: .any)
        let reading = any["noticed.reading"]
        let weeks = any["noticed.weeks"]
        XCTAssertTrue(reading.waitForExistence(timeout: UITestApp.wait) || weeks.exists, "What I noticed opens")
        XCTAssertTrue(reading.waitForNonExistence(timeout: UITestApp.wait), "The weeks are read")
        XCTAssertTrue(weeks.waitForExistence(timeout: 1), "The weeks show at once")
        XCTAssertTrue(any["noticed.line.0"].waitForExistence(timeout: 1), "and the lines with them")
        let seeMyWeek = app.buttons["noticed.seeMyWeek"]
        XCTAssertTrue(seeMyWeek.isEnabled && seeMyWeek.isHittable)
        seeMyWeek.tap()
        XCTAssertTrue(seeMyWeek.waitForNonExistence(timeout: UITestApp.wait))
    }
}
