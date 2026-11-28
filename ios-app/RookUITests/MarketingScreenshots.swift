import XCTest

/// Captures the real app, in demo mode (`-RookDemoMode`), for the marketing site and App Store screenshots.
/// Skipped unless `ROOK_SCREENSHOT_DIR` is set for the test runner, e.g.
/// `TEST_RUNNER_ROOK_SCREENSHOT_DIR=/path xcodebuild test -only-testing:RookUITests/MarketingScreenshots …`
/// (see `scripts/capture-screenshots.sh`). Writes numbered PNGs into that folder.
final class MarketingScreenshots: XCTestCase {
    private var outDir: URL!
    /// Where each tapped control sits, as fractions of the screen, keyed by screenshot name (for tap hints).
    private var taps: [String: [String: Double]] = [:]
    /// Frames of the cards to crop for the site, in points, keyed by screenshot name.
    private var frames: [String: [String: Double]] = [:]
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUpWithError() throws {
        guard let dir = ProcessInfo.processInfo.environment["ROOK_SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("Set ROOK_SCREENSHOT_DIR to capture marketing screenshots.")
        }
        outDir = URL(fileURLWithPath: dir)
        try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
        continueAfterFailure = true
        app.launchArguments = ["-RookDemoMode"]
        // System prompts (Live Activities, notifications) shouldn't block the flow.
        addUIInterruptionMonitor(withDescription: "System alert") { alert in
            for label in ["Allow", "Always Allow", "OK"] where alert.buttons[label].exists {
                alert.buttons[label].tap()
                return true
            }
            return false
        }
    }

    func testCaptureMarketingScreens() throws {
        app.launch()
        XCTAssertTrue(element("dashboard.streak").waitForExistence(timeout: 20), "dashboard didn't load")
        settle(2)

        // Analytics: Personal Records (with its range filter) and Recent Exercises, then one exercise's trend.
        scroll(to: element("dashboard.records"))
        frame("analytics-records", element("dashboard.records"))
        shot("analytics-records")
        scroll(to: element("dashboard.recentExercises"))
        frame("analytics-recent", element("dashboard.recentExercises"))
        shot("analytics-recent")
        let firstExercise = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Barbell Bench Press'")).allElementsBoundByIndex.first { $0.isHittable }
        if let firstExercise {
            firstExercise.tap()
            if element("trend.range").waitForExistence(timeout: 10) {
                settle(2)
                frame("analytics-trend", element("trend.chart"))
                shot("analytics-trend")
                let range = element("trend.range")
                if range.buttons["All Time"].exists {
                    range.buttons["All Time"].tap()
                    settle(1.5)
                    shot("analytics-trend-all")
                }
            }
            app.navigationBars.buttons.element(boundBy: 0).tap()
            settle(1)
        }
        app.swipeDown(velocity: .fast)
        app.swipeDown(velocity: .fast)

        // A. Home screen with the Rook widget (the dashboard just refreshed its data).
        XCUIDevice.shared.press(.home)
        settle(2)
        addRookWidgetIfNeeded()
        shot("flow-a-home-widget")

        // B. Open Rook from its icon (leave any jiggle / edit mode first).
        XCUIDevice.shared.press(.home)
        settle(1)
        // The widget is also an "Rook" icon element (value "Widget"); pick the app icon.
        let icon = springboard.icons.matching(identifier: "Rook").allElementsBoundByIndex
            .first { ($0.value as? String) != "Widget" } ?? springboard.icons["Rook"].firstMatch
        if !icon.isHittable { springboard.swipeLeft(); settle(1) }
        mark("flow-b-home-icon", icon, in: springboard)
        shot("flow-b-home-icon")
        icon.tap()
        XCTAssertTrue(element("dashboard.newWorkout").waitForExistence(timeout: 15))
        settle(1.5)

        // C. The dashboard and its + button.
        mark("flow-c-dashboard", element("dashboard.newWorkout"))
        shot("flow-c-dashboard")
        element("dashboard.newWorkout").tap()
        XCTAssertTrue(element("builder.ai").waitForExistence(timeout: 10))
        settle(1)
        mark("flow-c-new-workout", element("builder.ai"))
        shot("flow-c-new-workout")

        // D. Build it with AI.
        element("builder.ai").tap()
        let prompt = element("ai.prompt")
        XCTAssertTrue(prompt.waitForExistence(timeout: 10))
        prompt.tap()
        prompt.typeText("Push day, 45 minutes, focus on chest")
        settle(0.5)
        mark("flow-d-ai-prompt", element("ai.generate"))
        shot("flow-d-ai-prompt")
        element("ai.generate").tap()
        settle(2.2)
        shot("flow-d-ai-progress")
        XCTAssertTrue(element("review.start").waitForExistence(timeout: 20))
        settle(1)
        mark("flow-d-ai-review", element("review.start"))
        shot("flow-d-ai-review")

        // E. Start the workout.
        element("review.start").tap()
        XCTAssertTrue(element("execution.next").waitForExistence(timeout: 15))
        settle(3)
        shot("flow-e-execution")

        // F. Lock the phone: the workout keeps running on the Lock Screen.
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        settle(2)
        XCUIDevice.shared.press(.home) // wake the screen without unlocking
        settle(3)
        // The first Live Activity asks for permission inline on the Lock Screen.
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN {'Allow', 'Always Allow'}")).firstMatch
        if allow.waitForExistence(timeout: 3) {
            allow.tap()
            settle(2)
        }
        shot("flow-f-lock-screen")

        let json = try JSONSerialization.data(withJSONObject: taps, options: [.prettyPrinted, .sortedKeys])
        try json.write(to: outDir.appendingPathComponent("taps.json"))
        let framesJSON = try JSONSerialization.data(withJSONObject: frames, options: [.prettyPrinted, .sortedKeys])
        try framesJSON.write(to: outDir.appendingPathComponent("frames.json"))
    }

    private func frame(_ name: String, _ control: XCUIElement) {
        guard control.exists else { return }
        // Points, plus the screen width in points; the site's crop script scales by image width / screenWidth.
        let f = control.frame
        frames[name] = ["x": f.minX, "y": f.minY, "width": f.width, "height": f.height, "screenWidth": app.frame.width]
    }

    private func mark(_ name: String, _ control: XCUIElement, in root: XCUIApplication? = nil) {
        guard control.exists else { return }
        let bounds = (root ?? app).frame
        let frame = control.frame
        taps[name] = [
            "x": Double((frame.midX - bounds.minX) / bounds.width),
            "y": Double((frame.midY - bounds.minY) / bounds.height),
        ]
    }

    // MARK: - Helpers

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func settle(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func scroll(to target: XCUIElement, maxSwipes: Int = 8) {
        var swipes = 0
        while swipes < maxSwipes, !(target.exists && target.isHittable && target.frame.maxY < app.frame.maxY * 0.8) {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
        settle(1)
    }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        try? screenshot.pngRepresentation.write(to: outDir.appendingPathComponent("\(name).png"))
    }

    /// Adds Rook's Overview widget to the first home screen page through the widget gallery. Best effort:
    /// the springboard UI changes between iOS versions, so failures are logged rather than fatal.
    private func addRookWidgetIfNeeded() {
        // The icon is one "Rook" element; a widget adds another.
        if springboard.descendants(matching: .any).matching(identifier: "Rook").count > 1 { return }
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).press(forDuration: 1.5)
        settle(1)
        let edit = springboard.buttons["Edit"]
        if edit.waitForExistence(timeout: 3) {
            edit.tap()
            let addWidget = springboard.buttons["Add Widget"]
            if addWidget.waitForExistence(timeout: 3) { addWidget.tap() }
        } else if springboard.buttons["Add Widget"].exists {
            springboard.buttons["Add Widget"].tap()
        }
        let search = springboard.searchFields["Search Widgets"]
        guard search.waitForExistence(timeout: 5) else {
            XCTContext.runActivity(named: "Widget gallery didn't open") { _ in }
            XCUIDevice.shared.press(.home)
            return
        }
        search.tap()
        search.typeText("Rook")
        settle(1.5)
        // The app's row sits about 87 pt below the search field's center.
        settle(1)
        springboard.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: springboard.frame.width * 0.4, dy: search.frame.midY + 87)).tap()
        settle(2)
        // The label carries a leading space (" Add Widget"), so match on contains.
        let add = springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
        if add.waitForExistence(timeout: 5) { add.tap() }
        settle(2)
        let done = springboard.buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 3) { done.tap() }
        settle(2)
    }
}
