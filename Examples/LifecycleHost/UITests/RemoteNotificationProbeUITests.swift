#if os(iOS)
import XCTest

@MainActor
final class RemoteNotificationProbeUITests: XCTestCase {
    func testPublicHandlerReturnsNonNoDataExactlyOnce() throws {
        let app = launchedApplication()
        try sendAndWait(app, result: "failed", handler: "primary")
    }

    func testNoMountedHandlerCompletesWithNoData() throws {
        let app = launchedApplication()
        let toggle = app.buttons["remoteTogglePrimary"]
        try toggle.requireExistence()
        toggle.tap()
        try sendAndWait(app, result: "noData")
    }

    func testPrecedenceArbitraryUnmountAndRemount() throws {
        let app = launchedApplication()
        let secondary = app.buttons["remoteToggleSecondary"]
        let tertiary = app.buttons["remoteToggleTertiary"]
        let primary = app.buttons["remoteTogglePrimary"]
        try secondary.requireExistence()
        try tertiary.requireExistence()
        try primary.requireExistence()

        secondary.tap()
        try sendAndWait(app, result: "newData", handler: "secondary")

        tertiary.tap()
        secondary.tap()
        try sendAndWait(app, result: "noData", handler: "tertiary")

        tertiary.tap()
        try sendAndWait(app, result: "failed", handler: "primary")

        primary.tap()
        try sendAndWait(app, result: "noData")

        primary.tap()
        try sendAndWait(app, result: "failed", handler: "primary")
    }

    func testRefreshPreservesMountedHandlerPriority() throws {
        let app = launchedApplication()
        let secondary = app.buttons["remoteToggleSecondary"]
        let refresh = app.buttons["remoteRefreshSecondary"]
        try secondary.requireExistence()
        try refresh.requireExistence()

        secondary.tap()
        try sendAndWait(app, result: "newData", handler: "secondary")

        refresh.tap()
        try sendAndWait(app, result: "failed", handler: "secondary")
    }

    private func launchedApplication() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        return app
    }

    private func sendAndWait(
        _ app: XCUIApplication,
        result: String,
        handler: String? = nil,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let send = app.buttons["remoteSendNotification"]
        try send.requireExistence(file: file, line: line)
        let count = app.element("remoteCompletionCount")
        let before = try count.requiredInt(file: file, line: line)

        send.tap()
        XCTAssertTrue(
            count.reachesLabel("\(before + 1)"),
            "Expected completion count to advance from \(before)",
            file: file,
            line: line
        )
        let resultElement = app.element("remoteCompletionResult")
        XCTAssertTrue(resultElement.reachesLabel(result), file: file, line: line)
        if let handler {
            let handlerElement = app.element("remoteHandler")
            XCTAssertTrue(handlerElement.reachesLabel(handler), file: file, line: line)
        }
    }
}
#endif
