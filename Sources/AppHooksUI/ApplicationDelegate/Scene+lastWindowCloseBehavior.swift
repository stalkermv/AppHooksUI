#if os(macOS)
import SwiftUI

extension Scene {
    /// Sets how the application behaves when its last window closes.
    ///
    /// Install ``ApplicationDelegate`` with `@NSApplicationDelegateAdaptor` in
    /// your `App`. Applying this modifier without installing the adaptor stops
    /// the app with an error.
    ///
    /// Pass ``LastWindowCloseBehavior/automatic`` to restore the system default
    /// for the app's scenes.
    @MainActor
    public func lastWindowCloseBehavior(
        _ behavior: LastWindowCloseBehavior
    ) -> some Scene {
        LastWindowCloseBehaviorScene(content: self, behavior: behavior)
    }
}

@MainActor
private struct LastWindowCloseBehaviorScene<Content: Scene>: Scene {
    private let content: Content

    init(content: Content, behavior: LastWindowCloseBehavior) {
        self.content = content
        guard let delegate = ApplicationDelegate.installed else {
            preconditionFailure(
                "AppHooksUI.lastWindowCloseBehavior(_:) requires @NSApplicationDelegateAdaptor(ApplicationDelegate.self) on your App."
            )
        }
        delegate.lastWindowCloseBehavior = behavior
    }

    var body: some Scene {
        content
    }
}
#endif
