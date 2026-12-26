import SwiftUI
import UserNotifications

extension View {
    /// Registers an asynchronous foreground-notification presentation policy
    /// for the lifetime of this view.
    ///
    /// The policy stays registered while a pushed screen, a sheet or another
    /// tab covers the view. If several views set one, the most recently shown
    /// view wins.
    @MainActor
    public func userNotificationPresentationOptions(
        _ presentationOptions: @escaping @Sendable (UNNotification) async -> UNNotificationPresentationOptions
    ) -> some View {
        modifier(PresentUserNotificationViewModifier(presentationOptions))
    }

    /// Registers a fixed foreground-notification presentation policy for the
    /// lifetime of this view.
    @MainActor
    public func userNotificationPresentationOptions(
        _ options: UNNotificationPresentationOptions
    ) -> some View {
        modifier(PresentUserNotificationViewModifier { _ in options })
    }
}

@MainActor
private struct PresentUserNotificationViewModifier: ViewModifier {
    @EnvironmentObject private var delegate: ApplicationDelegate
    @State private var registration = HandlerRegistration<UserNotificationCenter.PresentationHandler>()

    private let policyRevision = UUID()
    let presentationOptions: @Sendable (UNNotification) async -> UNNotificationPresentationOptions

    init(_ presentationOptions: @escaping @Sendable (UNNotification) async -> UNNotificationPresentationOptions) {
        self.presentationOptions = presentationOptions
    }

    func body(content: Content) -> some View {
        content
            .onAppear {
                delegate.userNotificationCenter.showPresentationHandler(registration, presentationOptions)
            }
            .onChange(of: policyRevision) {
                delegate.userNotificationCenter.updatePresentationHandler(registration, presentationOptions)
            }
    }
}
