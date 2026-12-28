import Combine
import Foundation
import SwiftUI
import UserNotifications

#if os(iOS)
import UIKit
public typealias AppDelegateBase = UIResponder & UIApplicationDelegate
public typealias PlatformApplication = UIApplication
public typealias LaunchOptionsKey = UIApplication.LaunchOptionsKey
#elseif os(macOS)
import AppKit
import os
public typealias AppDelegateBase = NSObject & NSApplicationDelegate
public typealias PlatformApplication = NSApplication
#endif

/// Bridges platform application delegate callbacks into SwiftUI.
///
/// Install exactly one instance with the platform adaptor in the app entry
/// point. SwiftUI automatically injects this `ObservableObject` into the
/// environment. For lifecycle state, use SwiftUI's `scenePhase` and `onChange`.
@MainActor
public final class ApplicationDelegate: AppDelegateBase, ObservableObject {
    let userNotificationCenter = UserNotificationCenter()

    #if os(iOS)
    let deviceTokenEvents = BufferedPassthroughSubject<Result<Data, Error>, Never>()

    typealias RemoteNotificationHandler =
        @MainActor (PushNotification) -> RemoteNotificationResult

    var remoteNotificationHandlers = HandlerStack<RemoteNotificationHandler>()
    #elseif os(macOS)
    static weak var active: ApplicationDelegate?

    private let lastWindowCloseBehaviorLock = OSAllocatedUnfairLock(
        initialState: LastWindowCloseBehavior.automatic
    )

    var lastWindowCloseBehavior: LastWindowCloseBehavior {
        get { lastWindowCloseBehaviorLock.withLock { $0 } }
        set { lastWindowCloseBehaviorLock.withLock { $0 = newValue } }
    }
    #endif

    public override init() {
        super.init()
        #if os(macOS)
        Self.active = self
        #endif
    }

    #if os(iOS)
    public func application(
        _ application: PlatformApplication,
        willFinishLaunchingWithOptions launchOptions: [LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        installUserNotificationDelegate()
        return true
    }

    public func application(
        _ application: PlatformApplication,
        didFinishLaunchingWithOptions launchOptions: [LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        installUserNotificationDelegate()
        return true
    }

    public func application(
        _ application: PlatformApplication,
        didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data
    ) {
        deviceTokenEvents.send(.success(deviceToken))
    }

    public func application(
        _ application: PlatformApplication,
        didFailToRegisterForRemoteNotificationsWithError error: Error
    ) {
        deviceTokenEvents.send(.failure(error))
    }

    public func application(
        _ application: PlatformApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        let result = remoteNotificationHandlers.current?(
            PushNotification(userInfo: userInfo)
        ) ?? .noData
        completionHandler(result)
    }

    #elseif os(macOS)
    public nonisolated override func responds(to aSelector: Selector!) -> Bool {
        if aSelector == #selector(NSApplicationDelegate.applicationShouldTerminateAfterLastWindowClosed(_:)) {
            return lastWindowCloseBehaviorLock.withLock { $0 != .automatic }
        }
        return super.responds(to: aSelector)
    }

    public func applicationWillFinishLaunching(_ notification: Notification) {
        guard notification.object is PlatformApplication else { return }
        installUserNotificationDelegate()
    }

    public func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        lastWindowCloseBehavior == .terminate
    }
    #endif

    private func installUserNotificationDelegate() {
        UNUserNotificationCenter.current().delegate = userNotificationCenter
    }
}
