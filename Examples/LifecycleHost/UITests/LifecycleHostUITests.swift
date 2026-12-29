import XCTest

@MainActor
final class LifecycleHostUITests: XCTestCase {
    func testNativeEnvironmentAndLifecycle() throws {
        let app = XCUIApplication()
        try launch(app)
        let phase = app.element("applicationPhase")
        try phase.requireExistence()
        #if os(macOS)
        try requireInputReady(app)
        #endif
        try phase.waitForLabel("active", timeout: 10)
        try app.element("initialStage").waitForLabel("mounted", timeout: 10)
        let delegateLabel = try app.element("delegateReady").requiredLabel()
        XCTAssertTrue(delegateLabel.contains("ApplicationDelegate"), delegateLabel)
        try app.element("notificationDelegateReady").waitForLabel("installed", timeout: 10)

        #if os(iOS)
        XCUIDevice.shared.press(.home)
        try waitForAnyLabel(["inactive", "background"], element: phase)
        try phase.waitForLabel("background", timeout: 10)
        #else
        app.typeKey("h", modifierFlags: .command)
        XCUIApplication(bundleIdentifier: "com.apple.finder").activate()
        try waitForNonForeground(app)
        try waitForAnyLabel(["inactive", "background"], element: phase)
        #endif
        app.activate()
        try phase.waitForLabel("active", timeout: 10)
        let history = try app.element("phaseHistory").requiredLabel()
        XCTAssertTrue(history.contains("inactive"), history)
        #if os(iOS)
        XCTAssertTrue(history.contains("background"), history)
        #endif
    }

    func testInitialDeliveryOnRemount() throws {
        let app = XCUIApplication()
        try launch(app)
        let phase = app.element("applicationPhase")
        try phase.requireExistence()
        #if os(macOS)
        try requireInputReady(app)
        #endif
        try phase.waitForLabel("active", timeout: 10)
        try app.element("initialStage").waitForLabel("mounted", timeout: 10)
        let count = app.element("initialCount")
        let before = try count.requiredInt()
        let historyBefore = try app.element("phaseHistory").requiredLabel()
        try toggleHandler(app)
        try app.element("initialStage").waitForLabel("unmounted", timeout: 10)
        try toggleHandler(app)
        try app.element("initialStage").waitForLabel("mounted", timeout: 10)
        try count.waitForLabel("\(before + 1)", timeout: 10)
        let historyAfter = try app.element("phaseHistory").requiredLabel()
        XCTAssertEqual(historyAfter, historyBefore)
    }

    #if os(macOS)
    /// Activates the app and requires it foreground with a reachable window
    /// before the baseline is read.
    private func requireInputReady(_ app: XCUIApplication) throws {
        app.activate()
        try waitForCondition("the app is running foreground") {
            app.state == .runningForeground
        }
        try waitForCondition("the app owns a hittable window") {
            let window = app.windows.firstMatch
            return window.exists && window.isHittable
        }
    }
    #endif

    /// Activates the toggle with the platform's own input. macOS verifies the
    /// target and clicks; iOS taps exactly as before.
    private func toggleHandler(_ app: XCUIApplication) throws {
        #if os(macOS)
        try requireTargetReady(app.buttons["toggleHandler"])
        app.buttons["toggleHandler"].click()
        #else
        app.buttons["toggleHandler"].tap()
        #endif
    }

    #if os(macOS)
    private func requireTargetReady(_ element: XCUIElement) throws {
        try waitForCondition("the toggle control exists and is hittable") {
            element.exists && element.isHittable
        }
    }
    #endif

    /// Bounded wait that throws on timeout, so a failed precondition stops the
    /// test instead of letting it interact anyway.
    private func waitForCondition(
        _ description: String,
        file: StaticString = #filePath,
        line: UInt = #line,
        predicate: @escaping () -> Bool
    ) throws {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in predicate() }, object: nil
        )
        _ = try XCTUnwrap(
            XCTWaiter.wait(for: [expectation], timeout: 10) == .completed ? true : nil,
            "Precondition not satisfied: \(description)",
            file: file,
            line: line
        )
    }

    private func launch(_ app: XCUIApplication) throws {
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        #if os(macOS)
        if !app.element("applicationPhase").waitForExistence(timeout: 3) {
            app.typeKey("n", modifierFlags: .command)
        }
        #endif
        try app.element("applicationPhase").requireExistence()
    }

    #if os(iOS)
    func testPresentationPolicyUpdatesWithoutRemount() throws {
        let app = XCUIApplication()
        try launch(app)
        try sendNotification(in: app)
        try app.element("presentationResult").waitForLabel("shown", timeout: 10)
        app.buttons["togglePresentation"].tap()
        try sendNotification(in: app)
        try app.element("presentationResult").waitForLabel("hidden", timeout: 10)
    }

    func testNotificationResponseReachesMountedView() throws {
        let app = XCUIApplication()
        try launch(app)
        try sendNotification(in: app)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let banner = springboard.staticTexts["AppHooksUI verification"].firstMatch
        try banner.requireExistence()
        banner.tap()
        try app.element("responseCount").waitForLabel("1", timeout: 10)
    }

    private func sendNotification(in app: XCUIApplication) throws {
        try app.buttons["sendNotification"].requireExistence()
        app.buttons["sendNotification"].tap()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 2) { allow.tap() }
    }
    #endif

    private func waitForAnyLabel(
        _ labels: [String],
        element: XCUIElement,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        try element.requireExistence(file: file, line: line)
        let predicate = NSPredicate(
            block: { _, _ in labels.contains(element.label) }
        )
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: nil)
        _ = try XCTUnwrap(
            XCTWaiter.wait(for: [expectation], timeout: 10) == .completed ? true : nil,
            "Timed out waiting for one of labels \(labels); observed '\(element.label)'",
            file: file,
            line: line
        )
    }

    #if os(macOS)
    private func waitForNonForeground(
        _ app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in app.state != .runningForeground },
            object: nil
        )
        _ = try XCTUnwrap(
            XCTWaiter.wait(for: [expectation], timeout: 10) == .completed ? true : nil,
            "Timed out waiting for application process to leave foreground; observed '\(app.state)'",
            file: file,
            line: line
        )
    }
    #endif
}
