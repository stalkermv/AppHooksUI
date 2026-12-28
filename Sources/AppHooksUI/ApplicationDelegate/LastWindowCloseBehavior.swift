#if os(macOS)
/// How a macOS application behaves when its last window closes.
///
/// Apply a behavior to a scene with `lastWindowCloseBehavior(_:)`.
public struct LastWindowCloseBehavior: Hashable, Sendable {
    private enum Storage: Hashable, Sendable {
        case automatic
        case keepRunning
        case terminate
    }

    private let storage: Storage

    private init(_ storage: Storage) {
        self.storage = storage
    }

    /// Defers to SwiftUI and AppKit's default for the app's scenes.
    ///
    /// By default, an app whose primary scene is a `Window` terminates when
    /// its last window closes, while one built with `WindowGroup` keeps running.
    public static let automatic = Self(.automatic)

    /// Keeps the application running after its last window closes.
    public static let keepRunning = Self(.keepRunning)

    /// Terminates the application when its last window closes.
    public static let terminate = Self(.terminate)
}
#endif
