#if os(iOS)
import Testing
import UIKit
@testable import AppHooksUI

@Suite("Remote notifications")
@MainActor
struct RemoteNotificationTests {
    @Test
    func noMountedHandlerCompletesWithNoData() {
        let delegate = ApplicationDelegate()
        var results: [RemoteNotificationResult] = []

        delegate.application(
            UIApplication.shared,
            didReceiveRemoteNotification: ["event": "unhandled"],
            fetchCompletionHandler: { results.append($0) }
        )

        #expect(results == [.noData])
    }

    @Test
    func newestShownHandlerReceivesPayloadAndCompletesOnce() {
        let delegate = ApplicationDelegate()
        var receivedEvents: [String] = []
        let first = delegate.show { notification in
            receivedEvents.append(notification.userInfo["event"] as? String ?? "missing")
            return .failed
        }
        let second = delegate.show { notification in
            receivedEvents.append(notification.userInfo["event"] as? String ?? "missing")
            return .newData
        }

        let results = delegate.receive(["event": "second"])

        #expect(receivedEvents == ["second"])
        #expect(results == [.newData])
        withExtendedLifetime((first, second)) {}
    }

    @Test
    func showingAgainGivesTheHighestPrecedence() {
        let delegate = ApplicationDelegate()
        let first = delegate.show { _ in .failed }
        let second = delegate.show { _ in .newData }

        delegate.remoteNotificationHandlers.activate(first) { _ in .failed }

        #expect(delegate.receive() == [.failed])
        withExtendedLifetime((first, second)) {}
    }

    @Test
    func updatingAHandlerPreservesItsPrecedence() {
        let delegate = ApplicationDelegate()
        let first = delegate.show { _ in .failed }
        let second = delegate.show { _ in .newData }

        delegate.remoteNotificationHandlers.update(first) { _ in .noData }

        #expect(delegate.receive() == [.newData])
        withExtendedLifetime((first, second)) {}
    }

    @Test
    func releasingSelectedHandlersRestoresTheSurvivingPredecessor() {
        let delegate = ApplicationDelegate()
        var registrations = [
            delegate.show { _ in .failed },
            delegate.show { _ in .noData },
            delegate.show { _ in .newData },
        ]
        #expect(delegate.receive() == [.newData])

        registrations.removeLast(2)

        #expect(delegate.receive() == [.failed])
        withExtendedLifetime(registrations) {}
    }

    @Test
    func releasingAnUnselectedHandlerDoesNotChangeTheCurrentOne() {
        let delegate = ApplicationDelegate()
        var registrations = [
            delegate.show { _ in .failed },
            delegate.show { _ in .newData },
        ]

        registrations.removeFirst()

        #expect(delegate.receive() == [.newData])
        withExtendedLifetime(registrations) {}
    }

    @Test
    func updatingARegistrationThatWasNeverShownDoesNotRegisterIt() {
        let delegate = ApplicationDelegate()
        let unshown = Registration()

        delegate.remoteNotificationHandlers.update(unshown) { _ in .failed }

        #expect(delegate.receive() == [.noData])
        withExtendedLifetime(unshown) {}
    }

    @Test
    func releasedHandlerIsNotRetained() {
        final class Probe {}
        let delegate = ApplicationDelegate()
        weak var captured: Probe?
        var registrations: [Registration] = []
        do {
            let probe = Probe()
            captured = probe
            registrations = [
                delegate.show { _ in
                    withExtendedLifetime(probe) { .newData }
                }
            ]
        }
        #expect(captured != nil)

        registrations.removeAll()

        #expect(captured == nil)
    }
}

private typealias Registration = HandlerRegistration<ApplicationDelegate.RemoteNotificationHandler>

private extension ApplicationDelegate {
    func show(_ handler: @escaping RemoteNotificationHandler) -> Registration {
        let registration = Registration()
        remoteNotificationHandlers.activate(registration, handler: handler)
        return registration
    }

    func receive(_ userInfo: [AnyHashable: Any] = [:]) -> [RemoteNotificationResult] {
        var results: [RemoteNotificationResult] = []
        application(
            UIApplication.shared,
            didReceiveRemoteNotification: userInfo,
            fetchCompletionHandler: { results.append($0) }
        )
        return results
    }
}
#endif
