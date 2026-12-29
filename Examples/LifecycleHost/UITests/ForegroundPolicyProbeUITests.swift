#if os(iOS)
import UserNotifications
import XCTest

@MainActor
final class ForegroundPolicyProbeUITests: XCTestCase {
    func testReturnedOptionsAndNoPolicy() throws {
        let app = try XCUIApplication.foregroundPolicyProbe(file: #filePath, line: #line)
        let requestID = sendAndWait(app, invocationCount: 1, handler: "primary")

        replayAndWait(
            app,
            replayCount: 1,
            optionsRawValue: UNNotificationPresentationOptions.banner.rawValue,
            requestID: requestID
        )

        app.buttons["foregroundTogglePrimary"].tap()
        replayAndWait(
            app,
            replayCount: 2,
            optionsRawValue: 0,
            requestID: requestID
        )
    }

    func testPrecedenceArbitraryUnmountAndRemount() throws {
        let app = try XCUIApplication.foregroundPolicyProbe(file: #filePath, line: #line)
        var invocationCount = 0
        var previousRequestID: String?

        invocationCount += 1
        previousRequestID = sendAndWait(
            app,
            invocationCount: invocationCount,
            handler: "primary",
            previousRequestID: previousRequestID
        )
        app.buttons["foregroundToggleSecondary"].tap()
        app.buttons["foregroundToggleTertiary"].tap()

        invocationCount += 1
        previousRequestID = sendAndWait(
            app,
            invocationCount: invocationCount,
            handler: "tertiary",
            previousRequestID: previousRequestID
        )
        app.buttons["foregroundToggleSecondary"].tap()

        invocationCount += 1
        previousRequestID = sendAndWait(
            app,
            invocationCount: invocationCount,
            handler: "tertiary",
            previousRequestID: previousRequestID
        )
        app.buttons["foregroundToggleTertiary"].tap()

        invocationCount += 1
        previousRequestID = sendAndWait(
            app,
            invocationCount: invocationCount,
            handler: "primary",
            previousRequestID: previousRequestID
        )
        app.buttons["foregroundTogglePrimary"].tap()
        app.buttons["foregroundTogglePrimary"].tap()

        invocationCount += 1
        previousRequestID = sendAndWait(
            app,
            invocationCount: invocationCount,
            handler: "primary",
            previousRequestID: previousRequestID
        )
    }

    func testRefreshOlderAndSelectedOptions() throws {
        let app = try XCUIApplication.foregroundPolicyProbe(file: #filePath, line: #line)
        app.buttons["foregroundToggleSecondary"].tap()
        let firstRequestID = sendAndWait(app, invocationCount: 1, handler: "secondary")
        replayAndWait(
            app,
            replayCount: 1,
            optionsRawValue: UNNotificationPresentationOptions.banner.union(.sound).rawValue,
            requestID: firstRequestID
        )

        app.buttons["foregroundRefreshPrimary"].tap()
        let secondRequestID = sendAndWait(app, invocationCount: 3, handler: "secondary")
        XCTAssertNotEqual(firstRequestID, secondRequestID)

        app.buttons["foregroundRefreshSecondary"].tap()
        let thirdRequestID = sendAndWait(app, invocationCount: 4, handler: "secondary")
        replayAndWait(
            app,
            replayCount: 2,
            optionsRawValue: UNNotificationPresentationOptions.banner.rawValue,
            requestID: thirdRequestID
        )
    }

    func testInFlightRefreshKeepsOriginalSnapshot() throws {
        let app = try XCUIApplication.foregroundPolicyProbe(file: #filePath, line: #line)
        app.buttons["foregroundToggleInFlight"].tap()
        let firstRequestID = sendAndWait(app, invocationCount: 1, handler: "inFlight")

        app.buttons["foregroundArmInFlight"].tap()
        defer { releaseGateIfPresent(app) }
        app.buttons["foregroundReplayLatest"].tap()

        XCTAssertTrue(
            app.element("foregroundInvocationCount").reachesLabel("2")
        )
        XCTAssertTrue(
            app.element("foregroundInFlightStartCount").reachesLabel("1")
        )

        app.buttons["foregroundRefreshInFlight"].tap()
        releaseGateIfPresent(app)
        replayAndWait(
            app,
            replayCount: 1,
            optionsRawValue: UNNotificationPresentationOptions.banner.rawValue,
            requestID: firstRequestID,
            startReplay: false
        )

        let secondRequestID = sendAndWait(app, invocationCount: 3, handler: "inFlight")
        replayAndWait(
            app,
            replayCount: 2,
            optionsRawValue: UNNotificationPresentationOptions.list.rawValue,
            requestID: secondRequestID
        )
    }

    func testInFlightUnmountRestoresPredecessor() throws {
        let app = try XCUIApplication.foregroundPolicyProbe(file: #filePath, line: #line)
        app.buttons["foregroundToggleInFlight"].tap()
        let firstRequestID = sendAndWait(app, invocationCount: 1, handler: "inFlight")

        app.buttons["foregroundArmInFlight"].tap()
        defer { releaseGateIfPresent(app) }
        app.buttons["foregroundReplayLatest"].tap()

        XCTAssertTrue(
            app.element("foregroundInvocationCount").reachesLabel("2")
        )
        XCTAssertTrue(
            app.element("foregroundInFlightStartCount").reachesLabel("1")
        )

        app.buttons["foregroundToggleInFlight"].tap()
        releaseGateIfPresent(app)
        replayAndWait(
            app,
            replayCount: 1,
            optionsRawValue: UNNotificationPresentationOptions.banner.rawValue,
            requestID: firstRequestID,
            startReplay: false
        )

        let secondRequestID = sendAndWait(app, invocationCount: 3, handler: "primary")
        replayAndWait(
            app,
            replayCount: 2,
            optionsRawValue: UNNotificationPresentationOptions.banner.rawValue,
            requestID: secondRequestID
        )
    }

    private func sendAndWait(
        _ app: XCUIApplication,
        invocationCount: Int,
        handler: String,
        previousRequestID: String? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> String {
        app.buttons["foregroundSendNotification"].tap()
        let count = app.element("foregroundInvocationCount")
        XCTAssertTrue(
            count.reachesLabel("\(invocationCount)", timeout: 20),
            file: file,
            line: line
        )
        let selected = app.element("foregroundSelectedHandler")
        XCTAssertTrue(
            selected.reachesLabel(handler, timeout: 20), file: file, line: line
        )
        let requestID = app.element("foregroundLastRequestID").label
        let scheduledRequestID = app.element("foregroundScheduledRequestID").label
        XCTAssertNotEqual(requestID, "none", file: file, line: line)
        XCTAssertNotEqual(scheduledRequestID, "none", file: file, line: line)
        XCTAssertEqual(requestID, scheduledRequestID, file: file, line: line)
        if let previousRequestID {
            XCTAssertNotEqual(requestID, previousRequestID, file: file, line: line)
        }
        return requestID
    }

    private func replayAndWait(
        _ app: XCUIApplication,
        replayCount: Int,
        optionsRawValue: UInt,
        requestID: String,
        startReplay: Bool = true,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        if startReplay { app.buttons["foregroundReplayLatest"].tap() }
        let count = app.element("foregroundReplayCount")
        XCTAssertTrue(
            count.reachesLabel("\(replayCount)", timeout: 20),
            file: file,
            line: line
        )
        let actualOptions = app.element("foregroundReplayOptionsRawValue")
        XCTAssertTrue(
            actualOptions.reachesLabel("\(optionsRawValue)", timeout: 20),
            file: file,
            line: line
        )
        let actualRequestID = app.element("foregroundReplayRequestID").label
        XCTAssertEqual(actualRequestID, requestID, file: file, line: line)
    }

    private func releaseGateIfPresent(_ app: XCUIApplication) {
        let release = app.buttons["foregroundReleaseInFlight"]
        guard release.waitForExistence(timeout: 2) else { return }
        release.tap()
    }
}
#endif
