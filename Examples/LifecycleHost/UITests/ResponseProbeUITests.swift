#if os(iOS)
import UserNotifications
import XCTest

private enum ResponseProbeStartupError: LocalizedError {
    case failed(String)

    var errorDescription: String? {
        guard case let .failed(message) = self else { return nil }
        return message
    }
}

@MainActor
final class ResponseProbeUITests: XCTestCase {
    func testPublicResponseReplayConsumers() throws {
        let app = try launchedApplication()
        try app.element("responseCaptureStage").waitForLabel("mounted")
        try app.element("responsePrimaryStage").waitForLabel("unmounted")
        try app.element("responseSecondaryStage").waitForLabel("unmounted")

        let first = try scheduleAndCapture(app, expectedCaptureCount: 1)
        let second = try scheduleAndCapture(app, expectedCaptureCount: 2)
        let third = try scheduleAndCapture(app, expectedCaptureCount: 3)
        XCTAssertNotEqual(first, second)
        XCTAssertNotEqual(second, third)
        XCTAssertNotEqual(first, third)

        app.buttons["responseToggleCapture"].tap()
        try app.element("responseCaptureStage").waitForLabel("unmounted")

        try replayAndWait(
            app, button: "responseReplayR1", acknowledgementCount: 1,
            requestID: first, consumerCount: 0
        )
        try replayAndWait(
            app, button: "responseReplayR2", acknowledgementCount: 2,
            requestID: second, consumerCount: 0
        )

        app.buttons["responseTogglePrimary"].tap()
        try app.element("responsePrimaryStage").waitForLabel("mounted")
        try app.element("responsePrimaryCount").waitForLabel("1")
        try app.element("responsePrimaryRequestID").waitForLabel(second)
        try app.element("responsePrimaryMainThread").waitForLabel("true")

        app.buttons["responseToggleSecondary"].tap()
        try app.element("responseSecondaryStage").waitForLabel("mounted")
        try replayAndWait(
            app, button: "responseReplayR1", acknowledgementCount: 3,
            requestID: first, consumerCount: 3, primaryCount: 2, secondaryCount: 1
        )

        app.buttons["responseTogglePrimary"].tap()
        try app.element("responsePrimaryStage").waitForLabel("unmounted")
        try app.element("responseSecondaryStage").waitForLabel("mounted")
        try replayAndWait(
            app, button: "responseReplayR2", acknowledgementCount: 4,
            requestID: second, consumerCount: 4, primaryCount: 2, secondaryCount: 2,
            primaryRequestID: first
        )

        app.buttons["responseTogglePrimary"].tap()
        try app.element("responsePrimaryStage").waitForLabel("mounted")
        try app.element("responseSecondaryStage").waitForLabel("mounted")
        try replayAndWait(
            app, button: "responseReplayR3", acknowledgementCount: 5,
            requestID: third, consumerCount: 6, primaryCount: 3, secondaryCount: 3
        )
    }

    private func launchedApplication(
        file: StaticString = #filePath, line: UInt = #line
    ) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-ApplePersistenceIgnoreState", "YES", "-AppHooksUIResponseProbe"
        ]
        app.launch()
        let authorization = app.element("responseAuthorization")
        let status = app.element("responseStatus")
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        var allowWasVisible = false
        let readiness = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                let visible = allow.exists
                if visible && !allowWasVisible { allow.tap() }
                allowWasVisible = visible
                let label = authorization.exists ? authorization.label : "<missing>"
                return label == "authorized"
                    || label == "authorization denied"
                    || label == "authorization error"
            },
            object: authorization
        )
        let waitResult = XCTWaiter.wait(for: [readiness], timeout: 60)
        let authorizationLabel = authorization.exists ? authorization.label : "<missing>"
        let statusLabel = status.exists ? status.label : "<missing>"
        guard authorizationLabel == "authorized" else {
            app.terminate()
            throw ResponseProbeStartupError.failed(
                "Response probe startup ended \(waitResult): "
                    + "authorization=\(authorizationLabel), status=\(statusLabel) "
                    + "at \(String(describing: file)):\(line)"
            )
        }
        try app.element("responseReady").requireExistence(file: file, line: line)
        try app.element("responseDelegateReady").waitForLabel("installed", file: file, line: line)
        return app
    }

    private func scheduleAndCapture(
        _ app: XCUIApplication,
        expectedCaptureCount: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws -> String {
        let schedule = app.buttons["responseScheduleNotification"]
        try schedule.requireExistence(file: file, line: line)
        schedule.tap()
        let scheduledID = try app.element("responseScheduledRequestID").requiredLabel(file: file, line: line)
        XCTAssertNotEqual(scheduledID, "none", file: file, line: line)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let banner = springboard.staticTexts[scheduledID].firstMatch
        try banner.requireExistence(timeout: 30, file: file, line: line)
        banner.tap()
        try app.element("responseCaptureCount")
            .waitForLabel("\(expectedCaptureCount)", file: file, line: line)
        let capturedID = try app.element("responseCaptureRequestID").requiredLabel(file: file, line: line)
        XCTAssertEqual(capturedID, scheduledID, file: file, line: line)
        try app.element("responseCaptureAction")
            .waitForLabel(UNNotificationDefaultActionIdentifier, file: file, line: line)
        try app.element("responseCaptureMainThread").waitForLabel("true", file: file, line: line)
        return capturedID
    }

    private func replayAndWait(
        _ app: XCUIApplication,
        button: String,
        acknowledgementCount: Int,
        requestID: String,
        consumerCount: Int? = nil,
        primaryCount: Int? = nil,
        secondaryCount: Int? = nil,
        primaryRequestID: String? = nil,
        secondaryRequestID: String? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let beforeActions = try app.element("responseConsumerReceiptCount").requiredInt(file: file, line: line)
        try app.buttons[button].requireExistence(file: file, line: line)
        app.buttons[button].tap()
        try assertAcknowledgement(
            app,
            acknowledgementCount: acknowledgementCount,
            requestID: requestID,
            consumerActionsBeforeReturn: beforeActions,
            file: file, line: line
        )
        if let consumerCount {
            try app.element("responseConsumerReceiptCount").waitForLabel("\(consumerCount)", file: file, line: line)
        }
        if let primaryCount {
            try app.element("responsePrimaryCount").waitForLabel("\(primaryCount)", file: file, line: line)
            try app.element("responsePrimaryRequestID")
                .waitForLabel(primaryRequestID ?? requestID, file: file, line: line)
            try app.element("responsePrimaryMainThread").waitForLabel("true", file: file, line: line)
        }
        if let secondaryCount {
            try app.element("responseSecondaryCount").waitForLabel("\(secondaryCount)", file: file, line: line)
            if secondaryCount > 0 {
                try app.element("responseSecondaryRequestID")
                    .waitForLabel(secondaryRequestID ?? requestID, file: file, line: line)
                try app.element("responseSecondaryMainThread").waitForLabel("true", file: file, line: line)
            }
        }
        try app.element("responseAckObservedCount")
            .waitForLabel("\(acknowledgementCount)", file: file, line: line)
    }
}

extension ResponseProbeUITests {
    private func assertAcknowledgement(
        _ app: XCUIApplication,
        acknowledgementCount: Int,
        requestID: String,
        consumerActionsBeforeReturn: Int,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        try app.element("responseAckReturnCount")
            .waitForLabel("\(acknowledgementCount)", file: file, line: line)
        try app.element("responseAckRequestID").waitForLabel(requestID, file: file, line: line)
        try app.element("responseAckAction")
            .waitForLabel(UNNotificationDefaultActionIdentifier, file: file, line: line)
        try app.element("responseAckMainThread").waitForLabel("true", file: file, line: line)
        let atReturn = try app.element("responseActionsAtReturn").requiredInt(file: file, line: line)
        XCTAssertEqual(
            try app.element("responseActionsBeforeReturn").requiredInt(file: file, line: line),
            atReturn, file: file, line: line
        )
        XCTAssertEqual(atReturn, consumerActionsBeforeReturn, file: file, line: line)
    }
}
#endif
