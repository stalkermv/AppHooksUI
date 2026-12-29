/// One view's handler. The view owns it through `@State`.
///
/// ``HandlerStack`` keeps only a weak reference, so the registration lasts
/// exactly as long as SwiftUI keeps the view's state: covering the view does
/// not end it, removing the view does.
final class HandlerRegistration<Handler> {
    fileprivate var handler: Handler?
}

/// Picks the handler of the most recently shown view that still exists.
///
/// Not thread-safe: the owner serializes access.
struct HandlerStack<Handler> {
    private struct Entry {
        weak var registration: HandlerRegistration<Handler>?
    }

    private var entries: [Entry] = []

    /// Sets the handler and gives its registration the highest precedence.
    mutating func activate(_ registration: HandlerRegistration<Handler>, handler: Handler) {
        registration.handler = handler
        entries.removeAll { $0.registration == nil || $0.registration === registration }
        entries.append(Entry(registration: registration))
    }

    /// Replaces the handler without changing its precedence.
    func update(_ registration: HandlerRegistration<Handler>, handler: Handler) {
        registration.handler = handler
    }

    var currentHandler: Handler? {
        entries.reversed().lazy.compactMap { $0.registration?.handler }.first
    }
}
