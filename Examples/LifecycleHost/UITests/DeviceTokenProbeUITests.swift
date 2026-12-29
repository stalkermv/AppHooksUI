#if os(iOS)
import Foundation
import XCTest

@MainActor
final class DeviceTokenProbeUITests: XCTestCase {
    func testPublicDeviceTokenRetentionAndRemount() throws {
        let app = XCUIApplication()
        app.launchArguments = [
            "-ApplePersistenceIgnoreState", "YES", "-AppHooksUIDeviceTokenProbe"
        ]
        app.launch()
        try app.element("deviceTokenProbeReady").requireExistence()

        let latestPayload = Data([0x20, 0x21]).base64EncodedString()
        let livePayload = Data([0x30, 0x31]).base64EncodedString()
        let remountPayload = Data([0x40, 0x41]).base64EncodedString()
        app.buttons["deviceTokenSendPreMount"].tap()
        app.buttons["deviceTokenSendLatestPreMount"].tap()

        app.buttons["deviceTokenTogglePrimary"].tap()
        try app.element("deviceTokenPrimaryStage").waitForLabel("mounted")
        try app.element("deviceTokenPrimaryCount").waitForLabel("1")
        try app.element("deviceTokenPrimaryPayload").waitForLabel(latestPayload)
        try app.element("deviceTokenPrimaryError").waitForLabel("none")
        try app.element("deviceTokenPrimaryMainThread").waitForLabel("true")

        app.buttons["deviceTokenToggleSecondary"].tap()
        try app.element("deviceTokenSecondaryStage").waitForLabel("mounted")
        try app.element("deviceTokenSecondaryCount").waitForLabel("0")

        app.buttons["deviceTokenSendLive"].tap()
        try app.element("deviceTokenPrimaryCount").waitForLabel("2")
        try app.element("deviceTokenSecondaryCount").waitForLabel("1")
        try app.element("deviceTokenPrimaryPayload").waitForLabel(livePayload)
        try app.element("deviceTokenSecondaryPayload").waitForLabel(livePayload)
        try app.element("deviceTokenPrimaryMainThread").waitForLabel("true")
        try app.element("deviceTokenSecondaryMainThread").waitForLabel("true")

        app.buttons["deviceTokenSendFailure"].tap()
        try app.element("deviceTokenPrimaryCount").waitForLabel("3")
        try app.element("deviceTokenSecondaryCount").waitForLabel("2")
        try app.element("deviceTokenPrimaryPayload").waitForLabel("none")
        try app.element("deviceTokenPrimaryError").waitForLabel("registrationFailed:17")
        try app.element("deviceTokenSecondaryError").waitForLabel("registrationFailed:17")

        app.buttons["deviceTokenTogglePrimary"].tap()
        app.buttons["deviceTokenToggleSecondary"].tap()
        try app.element("deviceTokenPrimaryStage").waitForLabel("unmounted")
        try app.element("deviceTokenSecondaryStage").waitForLabel("unmounted")
        app.buttons["deviceTokenTogglePrimary"].tap()
        app.buttons["deviceTokenToggleSecondary"].tap()
        try app.element("deviceTokenPrimaryStage").waitForLabel("mounted")
        try app.element("deviceTokenSecondaryStage").waitForLabel("mounted")
        try app.element("deviceTokenPrimaryCount").waitForLabel("3")
        try app.element("deviceTokenSecondaryCount").waitForLabel("2")

        app.buttons["deviceTokenSendRemount"].tap()
        try app.element("deviceTokenPrimaryCount").waitForLabel("4")
        try app.element("deviceTokenSecondaryCount").waitForLabel("3")
        try app.element("deviceTokenPrimaryPayload").waitForLabel(remountPayload)
        try app.element("deviceTokenSecondaryPayload").waitForLabel(remountPayload)
        try app.element("deviceTokenPrimaryError").waitForLabel("none")
        try app.element("deviceTokenSecondaryError").waitForLabel("none")
    }
}
#endif
