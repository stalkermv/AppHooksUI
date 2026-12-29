import Combine
import Foundation

/// Internal one-slot publisher for notification callbacks received before a
/// view subscribes. It is not a public lifecycle/event abstraction.
///
/// State and event queues use one lock. Each subscriber has one drain owner;
/// callbacks run outside the lock and reentrant sends enqueue behind the active
/// callback. Completion waits for the subscription handshake to return.
final class BufferedPassthroughSubject<Output, Failure: Error>: Subject, @unchecked Sendable {
    private enum Event {
        case value(Output)
        case completion(Subscribers.Completion<Failure>)
    }

    private final class SubscriberState {
        let id = UUID()
        let subscriber: AnySubscriber<Output, Failure>
        var demand: Subscribers.Demand = .none
        var isReady = false
        private var isDraining = false
        private(set) var isCancelled = false
        private var pendingEvents: [Event] = []
        private var nextEventIndex = 0

        init(_ subscriber: AnySubscriber<Output, Failure>) {
            self.subscriber = subscriber
        }

        // All state transitions run under the subject lock.
        func enqueue(_ event: Event) {
            if case .value = event { demand -= .max(1) }
            pendingEvents.append(event)
        }

        func cancel() {
            isCancelled = true
            pendingEvents.removeAll()
        }

        func beginDraining() -> Bool {
            guard isReady, !isCancelled, !isDraining else { return false }
            isDraining = true
            return true
        }

        func dequeue() -> Event? {
            guard !isCancelled, nextEventIndex < pendingEvents.count else {
                pendingEvents.removeAll(keepingCapacity: true)
                nextEventIndex = 0
                isDraining = false
                return nil
            }
            defer { nextEventIndex += 1 }
            return pendingEvents[nextEventIndex]
        }
    }

    private final class Token: Subscription, @unchecked Sendable {
        private let lock = NSLock()
        private weak var subject: BufferedPassthroughSubject?
        private let id: UUID

        init(subject: BufferedPassthroughSubject, id: UUID) {
            self.subject = subject
            self.id = id
        }

        func request(_ demand: Subscribers.Demand) {
            guard demand > .none else { return }
            let owner = lock.withLock { subject }
            owner?.request(demand, for: id)
        }

        func cancel() {
            let owner = lock.withLock {
                let owner = subject
                subject = nil
                return owner
            }
            owner?.cancel(id: id)
        }
    }

    private let lock = NSLock()
    private var buffered: Output?
    private var bufferedRecipientID: UUID?
    private var subscribers: [SubscriberState] = []
    private var completion: Subscribers.Completion<Failure>?

    func send(_ value: Output) {
        let recipients = lock.withLock {
            guard completion == nil else { return [SubscriberState]() }
            if subscribers.isEmpty {
                buffered = value
                bufferedRecipientID = nil
            }
            let recipients = subscribers.filter { !$0.isCancelled && $0.demand > .none }
            for state in recipients {
                state.enqueue(.value(value))
            }
            return recipients
        }
        recipients.forEach(drain)
    }

    func send(completion: Subscribers.Completion<Failure>) {
        let recipients = lock.withLock {
            guard self.completion == nil else { return [SubscriberState]() }
            self.completion = completion
            buffered = nil
            bufferedRecipientID = nil
            for state in subscribers {
                state.enqueue(.completion(completion))
            }
            return subscribers
        }
        recipients.forEach(drain)
    }

    func send(subscription: any Subscription) {
        subscription.request(.unlimited)
    }

    func receive<S: Subscriber>(subscriber: S) where S.Input == Output, S.Failure == Failure {
        let state = SubscriberState(AnySubscriber(subscriber))
        let token = Token(subject: self, id: state.id)
        lock.withLock {
            if let completion {
                state.enqueue(.completion(completion))
            } else if subscribers.isEmpty, buffered != nil {
                bufferedRecipientID = state.id
            }
            subscribers.append(state)
        }

        subscriber.receive(subscription: token)

        lock.withLock {
            guard !state.isCancelled else { return }
            state.isReady = true
            enqueueBufferedValue(for: state)
        }
        drain(state)
    }

    private func request(_ demand: Subscribers.Demand, for id: UUID) {
        let state = lock.withLock {
            guard completion == nil, let state = subscribers.first(where: { $0.id == id }) else {
                return Optional<SubscriberState>.none
            }
            state.demand += demand
            enqueueBufferedValue(for: state)
            return state
        }
        if let state { drain(state) }
    }

    private func cancel(id: UUID) {
        let successor = lock.withLock {
            guard let index = subscribers.firstIndex(where: { $0.id == id }) else {
                return Optional<SubscriberState>.none
            }
            let removed = subscribers.remove(at: index)
            removed.cancel()
            if bufferedRecipientID == id {
                bufferedRecipientID = subscribers.first?.id
                if let next = subscribers.first {
                    enqueueBufferedValue(for: next)
                    return next
                }
            }
            return nil
        }
        if let successor { drain(successor) }
    }

    /// Requires the subject lock.
    private func enqueueBufferedValue(for state: SubscriberState) {
        guard completion == nil, !state.isCancelled, state.demand > .none,
              bufferedRecipientID == state.id, let buffered else { return }
        self.buffered = nil
        bufferedRecipientID = nil
        state.enqueue(.value(buffered))
    }

    private func drain(_ state: SubscriberState) {
        guard lock.withLock({ state.beginDraining() }) else { return }
        while let event = nextEvent(for: state) {
            deliver(event, to: state)
        }
    }

    private func nextEvent(for state: SubscriberState) -> Event? {
        lock.withLock {
            let event = state.dequeue()
            if case .completion = event {
                subscribers.removeAll { $0 === state }
                state.cancel()
            }
            return event
        }
    }

    private func deliver(_ event: Event, to state: SubscriberState) {
        switch event {
        case let .value(value):
            let additionalDemand = state.subscriber.receive(value)
            lock.withLock {
                if !state.isCancelled, completion == nil {
                    state.demand += additionalDemand
                }
            }
        case let .completion(completion):
            state.subscriber.receive(completion: completion)
        }
    }
}
