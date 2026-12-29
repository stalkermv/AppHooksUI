#if os(iOS) || os(macOS)
import Foundation
import UserNotifications

/// Package-owned `UNUserNotificationCenterDelegate` plumbing.
///
/// View modifiers register handlers with this object for as long as their
/// views exist.
/// Registration is protected by a lock because UserNotifications may invoke
/// its delegate off the main actor.
final class UserNotificationCenter: NSObject, UNUserNotificationCenterDelegate, @unchecked Sendable {
    typealias PresentationHandler = @Sendable (UNNotification) async -> UNNotificationPresentationOptions

    let responseSubject = BufferedPassthroughSubject<UNNotificationResponse, Never>()

    private let lock = NSLock()
    private var presentationHandlers = HandlerStack<PresentationHandler>()

    /// Gives this policy the highest precedence.
    func activatePresentationHandler(
        _ registration: HandlerRegistration<PresentationHandler>,
        _ handler: @escaping PresentationHandler
    ) {
        lock.withLock {
            presentationHandlers.activate(registration, handler: handler)
        }
    }

    /// Replaces a policy without changing its precedence.
    func updatePresentationHandler(
        _ registration: HandlerRegistration<PresentationHandler>,
        _ handler: @escaping PresentationHandler
    ) {
        lock.withLock {
            presentationHandlers.update(registration, handler: handler)
        }
    }

    var currentPresentationHandler: PresentationHandler? {
        lock.withLock { presentationHandlers.currentHandler }
    }

    /// Called when a notification arrives while the app is in the foreground.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        guard let handler = currentPresentationHandler else { return [] }
        return await handler(notification)
    }

    /// Called when the user interacts with a delivered notification.
    ///
    /// The response is enqueued synchronously before the system callback is
    /// completed. This acknowledgement does not wait for SwiftUI actions.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        responseSubject.send(response)
        completionHandler()
    }
}
#endif
