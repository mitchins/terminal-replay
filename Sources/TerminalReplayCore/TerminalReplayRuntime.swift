import Foundation

/// Replay runtime orchestrating events across connections.
/// Designed for sequential advancement with inline, blocking handlers.
public final class TerminalReplayRuntime {
    private let scenario: TerminalReplayScenario
    private var eventIndex: Int = 0
    private var currentStep: Int = -1
    private var connectionStreams: [String: PerConnectionStream] = [:]
    private var isExhausted: Bool = false
    private var isAdvancing: Bool = false
    private let lock = NSLock()

    /// Initialize replay runtime with a validated scenario.
    public init(scenario: TerminalReplayScenario) throws {
        try scenario.validate()
        self.scenario = scenario

        // Pre-allocate streams for all connections
        let connectionIDs = Set(scenario.events.map(\.connectionID))
        for connID in connectionIDs {
            connectionStreams[connID] = PerConnectionStream(connectionID: connID)
        }
    }

    /// Current global step (0-indexed). Returns -1 if replay has not started.
    public var step: Int {
        lock.lock()
        defer { lock.unlock() }
        return currentStep
    }

    /// Get stream for a connection. Returns nil if connection does not exist in scenario.
    public func stream(for connectionID: String) -> PerConnectionStream? {
        lock.lock()
        defer { lock.unlock() }
        return connectionStreams[connectionID]
    }

    /// Advance replay by one global step and deliver one event to subscribed consumers.
    /// Returns false if replay is exhausted or if a nested/concurrent advance is attempted.
    public func advanceOneStep() -> Bool {
        lock.lock()
        if isAdvancing {
            lock.unlock()
            return false
        }

        // Return false if already exhausted.
        if isExhausted || eventIndex >= scenario.events.count {
            lock.unlock()
            return false
        }

        // Validation enforces one event per global step (0, 1, 2, ...).
        let event = scenario.events[eventIndex]
        let nextStep = event.step
        let stream = connectionStreams[event.connectionID]

        // Commit runtime step state before delivery to prevent re-entrant corruption.
        isAdvancing = true
        eventIndex += 1
        currentStep = nextStep
        if eventIndex >= scenario.events.count {
            isExhausted = true
        }
        lock.unlock()

        // Handlers run inline and may block advancement.
        stream?.deliverEvent(event)

        lock.lock()
        isAdvancing = false
        lock.unlock()

        return true
    }

    /// Replay all events to completion (blocking). All consumers should be subscribed before calling.
    public func replayToCompletion() throws {
        while advanceOneStep() {
            // Continue advancing until exhausted
        }
    }
}

/// Per-connection event stream. Consumers attach handlers here.
public final class PerConnectionStream {
    private let connectionID: String
    private var eventHandlers: [(TerminalReplayEvent) -> Void] = []
    private let handlerLock = NSLock()

    public init(connectionID: String) {
        self.connectionID = connectionID
    }

    /// Attach a consumer handler to receive events for this connection.
    public func onEvent(_ handler: @escaping (TerminalReplayEvent) -> Void) {
        handlerLock.lock()
        defer { handlerLock.unlock() }
        eventHandlers.append(handler)
    }

    /// Deliver an event to all attached consumers. Called by runtime.
    func deliverEvent(_ event: TerminalReplayEvent) {
        handlerLock.lock()
        let handlers = eventHandlers
        handlerLock.unlock()
        for handler in handlers {
            handler(event)
        }
    }
}
