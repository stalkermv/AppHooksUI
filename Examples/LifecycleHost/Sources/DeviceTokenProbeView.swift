#if os(iOS)
import SwiftUI
import UIKit
import AppHooksUI

private enum DeviceTokenProbeError: Error, LocalizedError {
    case registrationFailed(code: Int)

    var errorDescription: String? {
        switch self {
        case let .registrationFailed(code):
            "registrationFailed:\(code)"
        }
    }
}

@MainActor
struct DeviceTokenProbeView: View {
    @EnvironmentObject private var delegate: ApplicationDelegate
    @State private var primaryMounted = false
    @State private var secondaryMounted = false
    @State private var primary = DeviceTokenObservation()
    @State private var secondary = DeviceTokenObservation()

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                ProbeValue("ready", id: "deviceTokenProbeReady")
                Button("Toggle primary") { primaryMounted.toggle() }
                    .accessibilityIdentifier("deviceTokenTogglePrimary")
                Button("Toggle secondary") { secondaryMounted.toggle() }
                    .accessibilityIdentifier("deviceTokenToggleSecondary")
                Button("Send pre-mount token") {
                    sendToken(Data([0x10, 0x11]))
                }
                .accessibilityIdentifier("deviceTokenSendPreMount")
                Button("Send latest pre-mount token") {
                    sendToken(Data([0x20, 0x21]))
                }
                .accessibilityIdentifier("deviceTokenSendLatestPreMount")
                Button("Send live token") {
                    sendToken(Data([0x30, 0x31]))
                }
                .accessibilityIdentifier("deviceTokenSendLive")
                Button("Send registration failure") {
                    sendFailure()
                }
                .accessibilityIdentifier("deviceTokenSendFailure")
                Button("Send remount token") {
                    sendToken(Data([0x40, 0x41]))
                }
                .accessibilityIdentifier("deviceTokenSendRemount")
                DeviceTokenReadout(observation: primary, prefix: "deviceTokenPrimary")
                DeviceTokenReadout(observation: secondary, prefix: "deviceTokenSecondary")
                if primaryMounted {
                    DeviceTokenObserverView(observation: $primary)
                }
                if secondaryMounted {
                    DeviceTokenObserverView(observation: $secondary)
                }
            }
            .padding()
        }
        .accessibilityElement(children: .contain)
    }

    private func sendToken(_ token: Data) {
        delegate.application(
            UIApplication.shared,
            didRegisterForRemoteNotificationsWithDeviceToken: token
        )
    }

    private func sendFailure() {
        delegate.application(
            UIApplication.shared,
            didFailToRegisterForRemoteNotificationsWithError:
                DeviceTokenProbeError.registrationFailed(code: 17)
        )
    }
}

private struct DeviceTokenObservation {
    var stage = "unmounted"
    var count = 0
    var payload = "none"
    var error = "none"
    var mainThread = "none"

    mutating func record(_ result: Result<Data, Error>) {
        count += 1
        mainThread = String(Thread.isMainThread)
        switch result {
        case let .success(token):
            payload = token.base64EncodedString()
            error = "none"
        case let .failure(failure):
            payload = "none"
            error = (failure as? DeviceTokenProbeError)?.errorDescription
                ?? "unexpected \(type(of: failure)): \(failure)"
        }
    }
}

private struct DeviceTokenObserverView: View {
    @Binding var observation: DeviceTokenObservation

    var body: some View {
        Color.clear
            .frame(width: 1, height: 1)
            .onRegisterDeviceToken { observation.record($0) }
            .onAppear { observation.stage = "mounted" }
            .onDisappear { observation.stage = "unmounted" }
    }
}

private struct DeviceTokenReadout: View {
    let observation: DeviceTokenObservation
    let prefix: String

    var body: some View {
        ProbeValue(observation.stage, id: prefix + "Stage")
        ProbeValue(String(observation.count), id: prefix + "Count")
        ProbeValue(observation.payload, id: prefix + "Payload")
        ProbeValue(observation.error, id: prefix + "Error")
        ProbeValue(observation.mainThread, id: prefix + "MainThread")
    }
}
#endif
