#if os(iOS) || os(macOS)
import SwiftUI
import Testing
import UserNotifications
@testable import AppHooksUI

/// Hosts real SwiftUI hierarchies, so appearance callbacks and view state
/// lifetime come from SwiftUI itself.
///
/// Sheets are left out: a package test has no app or window scene, where they
/// neither present reliably nor release their content when dismissed.
@Suite("Handler lifetime", .serialized)
@MainActor
struct HandlerLifetimeTests {
    @Test
    func coveredRootStaysRegisteredAfterPush() async throws {
        let host = Host { model in
            NavigationStack(path: model.binding(\.path)) {
                Color.clear
                    .handlers(.first)
                    .tracked("root", in: model)
                    .navigationDestination(for: Int.self) { _ in
                        Color.clear.tracked("destination", in: model)
                    }
            }
        }
        try await host.wait { $0.shows("root") }

        host.model.path = [1]
        try await host.wait { $0.shows("destination") }

        #expect(await host.selected() == .first)
    }

    @Test
    func removedViewIsNoLongerCalled() async throws {
        let host = Host { model in
            VStack {
                if model.isMounted {
                    Color.clear.handlers(.first).tracked("view", in: model)
                }
            }
        }
        try await host.wait { $0.visible == ["view"] }
        #expect(await host.selected() == .first)

        host.model.isMounted = false
        try await host.wait { $0.visible == [] }

        try await host.expectSelected(nil)
    }

    @Test
    func popReturnsPrecedenceToTheRoot() async throws {
        let host = Host { model in
            NavigationStack(path: model.binding(\.path)) {
                Color.clear
                    .handlers(.first)
                    .tracked("root", in: model)
                    .navigationDestination(for: Int.self) { _ in
                        Color.clear.handlers(.second).tracked("destination", in: model)
                    }
            }
        }
        try await host.wait { $0.shows("root") }

        host.model.path = [1]
        try await host.wait { $0.shows("destination") }
        #expect(await host.selected() == .second)

        host.model.path = []
        try await host.wait { $0.shows("root") }
        #expect(await host.selected() == .first)
    }

    @Test
    func poppedDestinationIsNoLongerCalled() async throws {
        let host = Host { model in
            NavigationStack(path: model.binding(\.path)) {
                Color.clear
                    .tracked("root", in: model)
                    .navigationDestination(for: Int.self) { _ in
                        Color.clear.handlers(.second).tracked("destination", in: model)
                    }
            }
        }
        try await host.wait { $0.shows("root") }

        host.model.path = [1]
        try await host.wait { $0.shows("destination") }
        #expect(await host.selected() == .second)

        host.model.path = []
        try await host.wait { $0.shows("root") }
        try await host.expectSelected(nil)
    }

    @Test
    func lastShownTabWinsAndHiddenTabsStayRegistered() async throws {
        let host = Host { model in
            TabView(selection: model.binding(\.tab)) {
                Color.clear.handlers(.first).tracked("first", in: model)
                    .tabItem { Text("First") }
                    .tag(1)
                Color.clear.handlers(.second).tracked("second", in: model)
                    .tabItem { Text("Second") }
                    .tag(2)
                Color.clear.tracked("plain", in: model)
                    .tabItem { Text("Plain") }
                    .tag(3)
            }
        }
        try await host.wait { $0.shows("first") }
        #expect(await host.selected() == .first)

        for (tab, name, expected) in [
            (2, "second", Probe.second),
            (1, "first", .first),
            (2, "second", .second),
            (3, "plain", .second),
        ] {
            host.model.tab = tab
            try await host.wait { $0.shows(name) }
            #expect(await host.selected() == expected, "tab \(tab)")
        }
    }
}

// MARK: - Fixtures

/// Each probe answers both events with values that identify it.
private enum Probe: Equatable {
    case first
    case second

    var options: UNNotificationPresentationOptions {
        self == .first ? [.banner] : [.list]
    }

    #if os(iOS)
    var result: RemoteNotificationResult {
        self == .first ? .newData : .failed
    }
    #endif
}

private extension View {
    func handlers(_ probe: Probe) -> some View {
        #if os(iOS)
        onReceiveRemoteNotification { _ in probe.result }
            .userNotificationPresentationOptions(probe.options)
        #else
        userNotificationPresentationOptions(probe.options)
        #endif
    }

    func tracked(_ name: String, in model: HostModel) -> some View {
        onAppear { model.visible.insert(name) }
            .onDisappear { model.visible.remove(name) }
    }
}

@MainActor
private final class HostModel: ObservableObject {
    @Published var path: [Int] = []
    @Published var tab = 1
    @Published var isMounted = true
    var visible: Set<String> = []

    /// Whether `name` is the screen in front. iOS removes covered screens from
    /// `visible`; macOS reports no disappearance for a pushed-over root.
    func shows(_ name: String) -> Bool {
        #if os(iOS)
        visible == [name]
        #else
        visible.contains(name) && (name == "destination" || !visible.contains("destination"))
        #endif
    }

    func binding<Value>(_ keyPath: ReferenceWritableKeyPath<HostModel, Value>) -> Binding<Value> {
        Binding(get: { self[keyPath: keyPath] }, set: { self[keyPath: keyPath] = $0 })
    }
}

private struct HostRoot<Content: View>: View {
    @ObservedObject var model: HostModel
    let content: (HostModel) -> Content

    var body: some View {
        content(model)
    }
}

@MainActor
private final class Host {
    let model = HostModel()
    let delegate = ApplicationDelegate()

    #if os(iOS)
    private let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    #else
    private let window = NSWindow(
        contentRect: CGRect(x: 0, y: 0, width: 400, height: 400),
        styleMask: [.titled],
        backing: .buffered,
        defer: false
    )
    #endif

    init(@ViewBuilder content: @escaping (HostModel) -> some View) {
        let root = HostRoot(model: model, content: content).environmentObject(delegate)
        #if os(iOS)
        // Without a window scene, animated dismissals never finish.
        UIView.setAnimationsEnabled(false)
        window.rootViewController = UIHostingController(rootView: root)
        window.makeKeyAndVisible()
        #else
        window.isReleasedWhenClosed = false
        window.contentViewController = NSHostingController(rootView: root)
        window.orderFrontRegardless()
        #endif
    }

    isolated deinit {
        #if os(iOS)
        window.isHidden = true
        window.rootViewController = nil
        #else
        window.close()
        #endif
    }

    func wait(
        _ condition: (HostModel) -> Bool,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        for _ in 0..<500 where !condition(model) {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition(model), "visible: \(model.visible)", sourceLocation: sourceLocation)
        // Let transitions and the remaining callbacks of this update finish.
        try await Task.sleep(for: .milliseconds(700))
    }

    /// The probe that answers a notification event right now.
    func selected(sourceLocation: SourceLocation = #_sourceLocation) async -> Probe? {
        var presented: Probe?
        if let handler = delegate.userNotificationCenter.currentPresentationHandler {
            let options = await handler(makeNotification())
            presented = [Probe.first, .second].first { $0.options == options }
        }
        #if os(iOS)
        var received: RemoteNotificationResult?
        delegate.application(
            UIApplication.shared,
            didReceiveRemoteNotification: [:],
            fetchCompletionHandler: { received = $0 }
        )
        let pushed = [Probe.first, .second].first { $0.result == received }
        #expect(pushed == presented, "push \(String(describing: received))", sourceLocation: sourceLocation)
        #endif
        return presented
    }

    /// Removed view state is released asynchronously, so allow it some time.
    func expectSelected(_ expected: Probe?, sourceLocation: SourceLocation = #_sourceLocation) async throws {
        for _ in 0..<200 {
            if delegate.userNotificationCenter.currentPresentationHandler == nil, expected == nil { break }
            if expected != nil, await selected(sourceLocation: sourceLocation) == expected { break }
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(await selected(sourceLocation: sourceLocation) == expected, sourceLocation: sourceLocation)
    }
}

/// `UNNotification` has no public initializer; the probes never read it.
private func makeNotification() -> UNNotification {
    UNNotification(coder: EmptyCoder())!
}

private final class EmptyCoder: NSCoder {
    override var allowsKeyedCoding: Bool { true }
    override func decodeObject(forKey key: String) -> Any? { nil }
    override func decodeBool(forKey key: String) -> Bool { false }
    override func decodeInt64(forKey key: String) -> Int64 { 0 }
    override func containsValue(forKey key: String) -> Bool { false }
}
#endif
