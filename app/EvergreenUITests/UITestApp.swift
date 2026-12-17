import XCTest

/// Launching Evergreen for a UI test on the `-uiTest home` seed (Background/UITestSeed.swift): a throwaway in-memory
/// store, rules on, nothing to train with, today available, rain on the first training day and the next one out.
/// Nothing is read from or written to the device, and nothing reaches the network.
@MainActor
enum UITestApp {
    /// How long to wait for a screen: the week is worked out by the engine when the app opens.
    static let wait: TimeInterval = 15
    /// The text size for the large-text runs (the largest accessibility size).
    static let largestText = "UICTContentSizeCategoryAccessibilityXXXL"

    /// Starts the app on a seed (the home one unless asked), in English with a 24-hour clock so times read the same on
    /// every simulator, or with another `locale`. The home seed, and any other with `nearTen`, runs near 10 in the morning.
    /// `extra` adds launch arguments, such as the debug ones in Views/Debug/UITestArguments.swift.
    static func launch(
        seed: String = "home", textSize: String? = nil, locale: String = "en_GB", nearTen: Bool = false, extra: [String] = []
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest", seed, "-AppleLanguages", "(en)", "-AppleLocale", locale]
        // Keep the app near 10 a.m. even on overnight CI. No simulator settings are changed.
        if seed == "home" || nearTen {
            let utcHour = Int(Date().timeIntervalSince1970 / 3600) % 24
            let offset = (10 - utcHour + 36) % 24 - 12
            app.launchEnvironment["TZ"] = offset == 0 ? "UTC" : "Etc/GMT" + (offset < 0 ? "+" : "-") + String(abs(offset))
        }
        if seed == "home" { app.launchArguments.append("-uiTrainingToday") }
        if let textSize { app.launchArguments += ["-UIPreferredContentSizeCategoryName", textSize] }
        app.launchArguments += extra
        app.launch()
        return app
    }

    /// The first day of this week's table other than today, as YYYY-MM-DD, read from the table's own rows.
    static func anotherDayThisWeek(_ app: XCUIApplication) throws -> String {
        let thisWeek = app.buttons["today.thisWeek"]
        XCTAssertTrue(thisWeek.waitForExistence(timeout: wait))
        thisWeek.tap()
        XCTAssertTrue(app.descendants(matching: .any)["week.table"].waitForExistence(timeout: wait))
        let prefix = "week.day."
        let row = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
        // The next day at home can sit below the fold of the table.
        guard reveal(row, in: app) else { throw XCTSkip("This week's table has no day after today.") }
        return String(row.identifier.dropFirst(prefix.count))
    }

    /// The training seed always has a session today. A missing button is a test failure.
    static func startButton(_ app: XCUIApplication) throws -> XCUIElement {
        let start = app.buttons["today.start"]
        XCTAssertTrue(start.waitForExistence(timeout: wait))
        return start
    }

    static func openMyRules(_ app: XCUIApplication) {
        let settings = app.buttons["today.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: wait))
        settings.tap()
        let rules = app.buttons["settings.myRules"]
        // A tap while the sheet before it is still closing is lost.
        if !rules.waitForExistence(timeout: shortWait), settings.isHittable { settings.tap() }
        XCTAssertTrue(rules.waitForExistence(timeout: wait))
        rules.tap()
        XCTAssertTrue(app.buttons["rules.done"].waitForExistence(timeout: wait))
    }

    /// Goes through the whole workout: "Yes, I can" to a new movement, every set done, every rest skipped, until "Finish".
    static func doEverySet(_ app: XCUIApplication) -> XCUIElement {
        let finish = app.buttons["workout.finish"]
        for _ in 0..<maxSteps where !finish.exists {
            if app.buttons["workout.yesICan"].exists {
                app.buttons["workout.yesICan"].tap()
            } else if app.buttons["workout.skipRest"].exists {
                app.buttons["workout.skipRest"].tap()
            } else if app.buttons["workout.doneWithSet"].exists {
                app.buttons["workout.doneWithSet"].tap()
            } else if app.buttons["workout.skipUnreadable"].exists {
                app.buttons["workout.skipUnreadable"].tap()
            } else {
                _ = app.buttons["workout.doneWithSet"].waitForExistence(timeout: wait)
            }
        }
        return finish
    }

    /// Enough taps for five movements of up to four sets, each with a rest and a "Can you do one?".
    static let maxSteps = 60

    /// Runs Xcode's accessibility audit on the screen shown: labels, contrast, hit regions, Dynamic Type, clipped text.
    static func audit(_ app: XCUIApplication, checksTextSize: Bool = true) throws {
        // The system draws the navigation bar's buttons ("Done", "Close") itself, on a see-through glass capsule: the
        // audit reads the glass as their background and their text size as fixed. On iOS 27's glass bar, measured on a
        // light-mode screenshot, the text stands about 15:1 against the capsule, and its size is the system's, so those
        // two readings on buttons inside the bar are not counted; re-check if the bar's style changes. Everything the
        // app draws is counted.
        // Every navigation bar on screen: a sheet's bar over the one below it.
        let barFrames = app.navigationBars.allElementsBoundByIndex.map(\.frame)
        // Today's page scrolls under its pinned bottom bar (Start and Ask): an element of the page under it is read
        // against the bar. The bar's own controls are still counted.
        let bottom = app.otherElements["today.bottomBar"]
        let bottomFrame = bottom.exists ? bottom.frame : .null
        let bottomOwn = ["today.start", "ask.field", "ask.send"]
        // A day of the tour's week is one button as tall as its column: the audit reads its letter and kind against the
        // grey and white blocks of the whole column. ColourContrastTests measures both where they stand.
        let days = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'tour.day.'")).allElementsBoundByIndex.map(\.frame)
        try app.performAccessibilityAudit { issue in
            guard let element = issue.element else { return false }
            let inBar = element.elementType == .button && barFrames.contains { $0.contains(element.frame) }
            if [.contrast, .dynamicType].contains(issue.auditType), inBar { return true }
            // In a list a scene's headline is an element as large as the whole picture, so the audit reads it against the sun
            // and the hills. It stands on the sky's first colour, which ColourContrastTests measures on every sky.
            if issue.auditType == .contrast, element.identifier == "scene.headline" { return true }
            if issue.auditType == .contrast, days.contains(element.frame) { return true }
            let underBottom = element.frame.intersects(bottomFrame) && !bottomOwn.contains(element.identifier)
            if issue.auditType == .contrast, underBottom { return true }
            if issue.auditType == .dynamicType, !checksTextSize { return true }
            // Said in the log so a failure names the element, not only the kind of problem; still a failure.
            print("Accessibility audit: \(issue.compactDescription) on \(element.debugDescription)")
            return false
        }
    }

    /// Swipes Today (or any page) up until `element` is on screen and can be tapped, for rows below the fold. A row under
    /// Today's pinned bottom bar counts as below it: a tap there would land on the bar.
    @discardableResult
    static func reveal(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        for _ in 0..<maxScrolls {
            if element.waitForExistence(timeout: shortWait), element.isHittable {
                let bar = app.otherElements["today.bottomBar"]
                let underBar = bar.exists && bar.isHittable && element.frame.intersects(bar.frame)
                // A row cut by the bottom edge counts as hittable while its middle, where the tap goes, is off screen.
                let middleShown = element.frame.midY < app.frame.maxY - homeIndicatorHeight
                if middleShown, !underBar { return true }
            }
            app.swipeUp()
        }
        return element.waitForExistence(timeout: wait)
    }

    /// The strip at the bottom edge that iOS keeps for its own swipe.
    static let homeIndicatorHeight: CGFloat = 34
    /// How many swipes a test may take to bring an element below the fold on screen.
    static let maxScrolls = 6
    /// A short look for an element already on screen, between swipes.
    static let shortWait: TimeInterval = 1
}
