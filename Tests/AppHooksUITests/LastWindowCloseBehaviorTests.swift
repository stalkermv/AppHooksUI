#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import AppHooksUI

@Suite("Last window close behavior", .serialized)
@MainActor
struct LastWindowCloseBehaviorTests {
    private static let terminateSelector = #selector(
        NSApplicationDelegate.applicationShouldTerminateAfterLastWindowClosed(_:)
    )

    @Test("Automatic behavior leaves the system default untouched")
    func automaticBehaviorDefersToSystemDefault() {
        let delegate = ApplicationDelegate()

        #expect(delegate.lastWindowCloseBehavior == .automatic)
        #expect(!delegate.responds(to: Self.terminateSelector))
        #expect(
            delegate.responds(
                to: #selector(NSApplicationDelegate.applicationWillFinishLaunching(_:))
            )
        )
    }

    @Test("Keep-running scene modifier keeps the app alive when the last window closes")
    func keepRunningModifierRespondsFalse() {
        let delegate = ApplicationDelegate()
        _ = Window("Probe", id: "probe") { EmptyView() }
            .lastWindowCloseBehavior(.keepRunning)

        #expect(delegate.lastWindowCloseBehavior == .keepRunning)
        #expect(delegate.responds(to: Self.terminateSelector))
        #expect(!delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared))
    }

    @Test("Terminate scene modifier ends the app when the last window closes")
    func terminateModifierRespondsTrue() {
        let delegate = ApplicationDelegate()
        _ = WindowGroup("Probe") { EmptyView() }
            .lastWindowCloseBehavior(.terminate)

        #expect(delegate.lastWindowCloseBehavior == .terminate)
        #expect(delegate.responds(to: Self.terminateSelector))
        #expect(delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared))
    }

    @Test("Restoring automatic hides the delegate override again")
    func automaticModifierClearsOverride() {
        let delegate = ApplicationDelegate()
        _ = Window("Probe", id: "probe") { EmptyView() }
            .lastWindowCloseBehavior(.keepRunning)
        #expect(delegate.responds(to: Self.terminateSelector))

        _ = Window("Probe", id: "probe") { EmptyView() }
            .lastWindowCloseBehavior(.automatic)

        #expect(delegate.lastWindowCloseBehavior == .automatic)
        #expect(!delegate.responds(to: Self.terminateSelector))
    }
}
#endif
