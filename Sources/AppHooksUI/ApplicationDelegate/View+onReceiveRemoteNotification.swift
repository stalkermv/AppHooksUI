import SwiftUI

#if os(iOS)
/// Registers one SwiftUI handler for background APNs notifications.
extension View {
    /// Handles a remote notification and returns the result sent to UIKit.
    ///
    /// The library owns the system completion callback. The handler stays
    /// registered for as long as the view exists, including while a pushed
    /// screen, a sheet or another tab covers it. If several views handle
    /// pushes, the most recently shown one wins; removing it restores the one
    /// shown before. If no view handles the event, `.noData` is sent
    /// synchronously.
    @MainActor
    public func onReceiveRemoteNotification(
        _ handler: @escaping @MainActor (PushNotification) -> RemoteNotificationResult
    ) -> some View {
        modifier(ReceiveRemoteNotificationViewModifier(handler: handler))
    }
}

@MainActor
private struct ReceiveRemoteNotificationViewModifier: ViewModifier {
    @EnvironmentObject private var appDelegate: ApplicationDelegate
    @State private var registration = HandlerRegistration<ApplicationDelegate.RemoteNotificationHandler>()

    private let handlerRevision = UUID()
    let handler: @MainActor (PushNotification) -> RemoteNotificationResult

    func body(content: Content) -> some View {
        content
            .onAppear {
                appDelegate.remoteNotificationHandlers.show(registration, handler: handler)
            }
            .onChange(of: handlerRevision) {
                appDelegate.remoteNotificationHandlers.update(registration, handler: handler)
            }
    }
}
#endif
