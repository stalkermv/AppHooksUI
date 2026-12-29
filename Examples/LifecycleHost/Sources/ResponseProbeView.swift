import SwiftUI
import UserNotifications
import AppHooksUI

@MainActor
struct ResponseProbeView: View {
    @State private var state = ResponseProbeState()
    @State private var acknowledgementFacts = ResponseAcknowledgementFacts()

    var body: some View {
        let delegateReady = UNUserNotificationCenter.current().delegate == nil
            ? "missing"
            : "installed"

        ScrollView {
            VStack(spacing: 8) {
                ProbeValue(state.authorization, id: "responseAuthorization")
                ProbeValue(state.status, id: "responseStatus")
                ProbeValue(delegateReady, id: "responseDelegateReady")
                ProbeValue("ready", id: "responseReady")
                ProbeValue(state.scheduledRequestID, id: "responseScheduledRequestID")
                ProbeValue("\(state.capture.count)", id: "responseCaptureCount")
                ProbeValue(state.capture.requestID, id: "responseCaptureRequestID")
                ProbeValue(state.capture.actionIdentifier, id: "responseCaptureAction")
                ProbeValue(state.capture.mainThread, id: "responseCaptureMainThread")
                ProbeValue(state.capture.stage, id: "responseCaptureStage")
                ProbeValue(state.primary.stage, id: "responsePrimaryStage")
                ProbeValue("\(state.primary.count)", id: "responsePrimaryCount")
                ProbeValue(state.primary.requestID, id: "responsePrimaryRequestID")
                ProbeValue(state.primary.actionIdentifier, id: "responsePrimaryAction")
                ProbeValue(state.primary.mainThread, id: "responsePrimaryMainThread")
                ProbeValue(state.secondary.stage, id: "responseSecondaryStage")
                ProbeValue("\(state.secondary.count)", id: "responseSecondaryCount")
                ProbeValue(state.secondary.requestID, id: "responseSecondaryRequestID")
                ProbeValue(state.secondary.actionIdentifier, id: "responseSecondaryAction")
                ProbeValue(state.secondary.mainThread, id: "responseSecondaryMainThread")
                ProbeValue("\(state.acknowledgement.returnCount)", id: "responseAckReturnCount")
                ProbeValue("\(state.acknowledgement.observedCount)", id: "responseAckObservedCount")
                ProbeValue(state.acknowledgement.requestID, id: "responseAckRequestID")
                ProbeValue(state.acknowledgement.actionIdentifier, id: "responseAckAction")
                ProbeValue(state.acknowledgement.mainThread, id: "responseAckMainThread")
                ProbeValue("\(state.acknowledgement.actionsBeforeReturn)", id: "responseActionsBeforeReturn")
                ProbeValue("\(state.acknowledgement.actionsAtReturn)", id: "responseActionsAtReturn")
                ProbeValue("\(state.consumerReceiptCount)", id: "responseConsumerReceiptCount")

                Button("Schedule response notification") { scheduleNotification() }
                    .accessibilityIdentifier("responseScheduleNotification")
                Button("Toggle capture") { state.captureMounted.toggle() }
                    .accessibilityIdentifier("responseToggleCapture")
                Button("Toggle primary") { state.primaryMounted.toggle() }
                    .accessibilityIdentifier("responseTogglePrimary")
                Button("Toggle secondary") { state.secondaryMounted.toggle() }
                    .accessibilityIdentifier("responseToggleSecondary")
                Button("Replay response R1") { replayResponse(at: 0) }
                    .accessibilityIdentifier("responseReplayR1")
                Button("Replay response R2") { replayResponse(at: 1) }
                    .accessibilityIdentifier("responseReplayR2")
                Button("Replay response R3") { replayResponse(at: 2) }
                    .accessibilityIdentifier("responseReplayR3")

                if state.captureMounted {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .onUserNotificationResponse { response in
                            capture(response)
                        }
                        .onAppear { state.capture.stage = "mounted" }
                        .onDisappear { state.capture.stage = "unmounted" }
                }
                if state.primaryMounted {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .onUserNotificationResponse { response in
                            receive(response, consumer: .primary)
                        }
                        .onAppear { state.primary.stage = "mounted" }
                        .onDisappear { state.primary.stage = "unmounted" }
                }
                if state.secondaryMounted {
                    Color.clear
                        .frame(width: 1, height: 1)
                        .onUserNotificationResponse { response in
                            receive(response, consumer: .secondary)
                        }
                        .onAppear { state.secondary.stage = "mounted" }
                        .onDisappear { state.secondary.stage = "unmounted" }
                }
            }
            .padding()
            .accessibilityElement(children: .contain)
        }
        .task { await prepare() }
        .onDisappear { Task { await cleanupOwnedNotifications() } }
        .userNotificationPresentationOptions([.banner])
    }

    private enum Consumer { case primary, secondary }
}

extension ResponseProbeView {
    private func capture(_ response: UNNotificationResponse) {
        state.capturedResponses.append(response)
        state.capture.count += 1
        state.capture.requestID = response.notification.request.identifier
        state.capture.actionIdentifier = response.actionIdentifier
        state.capture.mainThread = Thread.isMainThread ? "true" : "false"
    }

    private func receive(_ response: UNNotificationResponse, consumer: Consumer) {
        state.consumerReceiptCount += 1
        let requestID = response.notification.request.identifier
        let action = response.actionIdentifier
        let mainThread = Thread.isMainThread ? "true" : "false"
        switch consumer {
        case .primary:
            state.primary.count += 1
            state.primary.requestID = requestID
            state.primary.actionIdentifier = action
            state.primary.mainThread = mainThread
        case .secondary:
            state.secondary.count += 1
            state.secondary.requestID = requestID
            state.secondary.actionIdentifier = action
            state.secondary.mainThread = mainThread
        }
        state.acknowledgement.observedCount = acknowledgementFacts.snapshot().count
    }

    private func prepare() async {
        let center = UNUserNotificationCenter.current()
        await cleanupOwnedNotifications()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            state.authorization = granted ? "authorized" : "authorization denied"
            state.status = granted ? "ready" : "authorization denied"
        } catch {
            state.authorization = "authorization error"
            state.status = "error: \(error.localizedDescription)"
        }
    }

    private func scheduleNotification() {
        state.requestNumber += 1
        let identifier = "apphooks.response.\(state.requestNumber).\(UUID().uuidString)"
        state.scheduledRequestID = identifier
        state.status = "scheduling"
        Task {
            do {
                let content = UNMutableNotificationContent()
                content.title = identifier
                content.body = identifier
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
                try await UNUserNotificationCenter.current().add(
                    UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
                )
                await MainActor.run { state.status = "scheduled" }
            } catch {
                await MainActor.run { state.status = "error: \(error.localizedDescription)" }
            }
        }
    }

    private func replayResponse(at index: Int) {
        guard state.capturedResponses.indices.contains(index) else {
            state.status = "error: missing captured response R\(index + 1)"
            return
        }
        let center = UNUserNotificationCenter.current()
        guard let delegate = center.delegate else {
            state.status = "error: missing notification delegate"
            return
        }
        let callback: ((
            UNUserNotificationCenter,
            UNNotificationResponse,
            @escaping @Sendable () -> Void
        ) -> Void)? = delegate.userNotificationCenter(_:didReceive:withCompletionHandler:)
        guard let callback else {
            state.status = "error: missing response callback"
            return
        }
        let response = state.capturedResponses[index]
        let requestID = response.notification.request.identifier
        let actionIdentifier = response.actionIdentifier
        let before = state.consumerReceiptCount
        let completion: @Sendable () -> Void = { [acknowledgementFacts] in
            _ = acknowledgementFacts.record(
                requestID: requestID,
                actionIdentifier: actionIdentifier,
                isMainThread: Thread.isMainThread
            )
        }
        callback(center, response, completion)
        let snapshot = acknowledgementFacts.snapshot()
        state.acknowledgement.returnCount = snapshot.count
        state.acknowledgement.observedCount = snapshot.count
        state.acknowledgement.requestID = snapshot.requestID
        state.acknowledgement.actionIdentifier = snapshot.actionIdentifier
        state.acknowledgement.mainThread = snapshot.isMainThread ? "true" : "false"
        state.acknowledgement.actionsBeforeReturn = before
        state.acknowledgement.actionsAtReturn = state.consumerReceiptCount
        state.status = "replayed"
    }

    private func cleanupOwnedNotifications() async {
        let center = UNUserNotificationCenter.current()
        let pendingIDs = await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests {
                continuation.resume(returning: $0.map(\.identifier))
            }
        }
        let deliveredIDs = await withCheckedContinuation { continuation in
            center.getDeliveredNotifications {
                continuation.resume(returning: $0.map { $0.request.identifier })
            }
        }
        let prefix = "apphooks.response."
        center.removePendingNotificationRequests(
            withIdentifiers: pendingIDs.filter { $0.hasPrefix(prefix) }
        )
        center.removeDeliveredNotifications(
            withIdentifiers: deliveredIDs.filter { $0.hasPrefix(prefix) }
        )
    }
}
