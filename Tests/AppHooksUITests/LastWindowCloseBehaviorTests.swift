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

    #if compiler(>=6.2)
    @Test("Constructing an uninstalled delegate cannot satisfy the scene modifier")
    func missingAdaptorFailsAtStartup() async {
        let result = await #expect(processExitsWith: .failure, observing: [\.standardErrorContent]) {
            await MainActor.run {
                let delegate = ApplicationDelegate()
                withExtendedLifetime(delegate) {
                    _ = WindowGroup { EmptyView() }.lastWindowCloseBehavior(.terminate)
                }
            }
        }
        #if DEBUG
        let diagnostic = String(decoding: result?.standardErrorContent ?? [], as: UTF8.self)
        #expect(diagnostic.contains("requires @NSApplicationDelegateAdaptor(ApplicationDelegate.self)"))
        #else
        _ = result
        #endif
    }

    @Test("The scene modifier targets the installed adaptor despite a second instance")
    func usesInstalledDelegate() async {
        await #expect(processExitsWith: .success) {
            await DelegateProbeApp.main()
        }
    }
    #endif

    @Test("Keep-running behavior declines termination")
    func keepRunningBehaviorRespondsFalse() {
        let delegate = ApplicationDelegate()
        delegate.lastWindowCloseBehavior = .keepRunning

        #expect(delegate.lastWindowCloseBehavior == .keepRunning)
        #expect(delegate.responds(to: Self.terminateSelector))
        #expect(!delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared))
    }

    @Test("Terminate behavior requests termination")
    func terminateBehaviorRespondsTrue() {
        let delegate = ApplicationDelegate()
        delegate.lastWindowCloseBehavior = .terminate

        #expect(delegate.lastWindowCloseBehavior == .terminate)
        #expect(delegate.responds(to: Self.terminateSelector))
        #expect(delegate.applicationShouldTerminateAfterLastWindowClosed(NSApplication.shared))
    }

    @Test("Restoring automatic hides the delegate override again")
    func automaticBehaviorClearsOverride() {
        let delegate = ApplicationDelegate()
        delegate.lastWindowCloseBehavior = .keepRunning
        #expect(delegate.responds(to: Self.terminateSelector))

        delegate.lastWindowCloseBehavior = .automatic

        #expect(delegate.lastWindowCloseBehavior == .automatic)
        #expect(!delegate.responds(to: Self.terminateSelector))
    }
}

private struct DelegateProbeApp: App {
    @NSApplicationDelegateAdaptor(ApplicationDelegate.self) private var delegate

    var body: some Scene {
        let extra = ApplicationDelegate()
        let scene = WindowGroup { EmptyView() }.lastWindowCloseBehavior(.terminate)
        // End the subprocess before SwiftUI opens a window or starts its event loop.
        let configured = delegate.lastWindowCloseBehavior == .terminate
        let untouched = extra.lastWindowCloseBehavior == .automatic
        let _ = exit(configured && untouched ? EXIT_SUCCESS : EXIT_FAILURE)
        scene
    }
}
#endif
