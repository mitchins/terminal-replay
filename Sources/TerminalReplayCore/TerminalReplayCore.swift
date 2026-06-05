import Foundation

/// Errors that can occur during replay scenario loading, validation, or codec operations.
public enum TerminalReplayError: Error, Sendable, Equatable {
    /// Schema version is unsupported or missing.
    case unsupportedSchemaVersion(Int)

    /// Metadata is invalid or missing required fields.
    case invalidMetadata(String)

    /// Connection ID is empty or malformed.
    case invalidConnectionID(String)

    /// Event has missing or invalid required fields for its type.
    case invalidEvent(Int, String)

    /// Global step sequence is not contiguous (e.g., steps are [0, 1, 3] instead of [0, 1, 2]).
    case nonContiguousGlobalSteps(missing: [Int])

    /// Per-connection step sequence is not contiguous.
    case nonContiguousConnectionSteps(connectionID: String, missing: [Int])

    /// Duplicate step values found in same connection.
    case duplicateConnectionSteps(connectionID: String, steps: [Int])

    /// PTY output event missing bytesBase64 or containing invalid base64.
    case invalidPTYBytes(step: Int, connectionID: String, reason: String)

    /// tmux_exec event missing required fields.
    case invalidTmuxExec(step: Int, connectionID: String, reason: String)

    /// resize event with invalid dimensions.
    case invalidResize(step: Int, connectionID: String, rows: Int?, cols: Int?)

    /// File I/O error.
    case fileIOError(String)

    /// JSON encoding/decoding error.
    case jsonError(String)
}

/// Metadata describing a terminal replay scenario.
public struct TerminalReplayMetadata: Codable, Sendable {
    public var scenarioName: String
    public var source: String
    public var capturedAtISO8601: String
    public var tmuxVersion: String?
    public var terminal: String?
    public var notes: String?

    public init(
        scenarioName: String,
        source: String,
        capturedAtISO8601: String,
        tmuxVersion: String? = nil,
        terminal: String? = nil,
        notes: String? = nil
    ) {
        self.scenarioName = scenarioName
        self.source = source
        self.capturedAtISO8601 = capturedAtISO8601
        self.tmuxVersion = tmuxVersion
        self.terminal = terminal
        self.notes = notes
    }
}

/// A single event in a terminal replay scenario.
public struct TerminalReplayEvent: Codable, Sendable {
    public enum EventType: String, Codable, Sendable {
        case ptyOutput = "pty_output"
        case ptyInput = "pty_input"
        case tmuxExec = "tmux_exec"
        case resize
    }

    public var type: EventType
    public var connectionID: String
    public var step: Int

    /// Byte stream fields
    public var bytesBase64: String?

    // tmux_exec fields
    public var command: String?
    public var stdout: String?
    public var stderr: String?
    public var exitStatus: Int32?

    // resize fields
    public var rows: Int?
    public var cols: Int?

    public struct BytePayload: Sendable {
        public var bytesBase64: String?

        public init(bytesBase64: String? = nil) {
            self.bytesBase64 = bytesBase64
        }
    }

    public struct ExecPayload: Sendable {
        public var command: String?
        public var stdout: String?
        public var stderr: String?
        public var exitStatus: Int32?

        public init(
            command: String? = nil,
            stdout: String? = nil,
            stderr: String? = nil,
            exitStatus: Int32? = nil
        ) {
            self.command = command
            self.stdout = stdout
            self.stderr = stderr
            self.exitStatus = exitStatus
        }
    }

    public struct ResizePayload: Sendable {
        public var rows: Int?
        public var cols: Int?

        public init(rows: Int? = nil, cols: Int? = nil) {
            self.rows = rows
            self.cols = cols
        }
    }

    public init(
        type: EventType,
        connectionID: String,
        step: Int,
        bytePayload: BytePayload = BytePayload(),
        execPayload: ExecPayload = ExecPayload(),
        resizePayload: ResizePayload = ResizePayload()
    ) {
        self.type = type
        self.connectionID = connectionID
        self.step = step
        bytesBase64 = bytePayload.bytesBase64
        command = execPayload.command
        stdout = execPayload.stdout
        stderr = execPayload.stderr
        exitStatus = execPayload.exitStatus
        rows = resizePayload.rows
        cols = resizePayload.cols
    }

    /// Create a PTY output event from raw bytes.
    public static func ptyOutput(connectionID: String, step: Int, bytes: ArraySlice<UInt8>) -> Self {
        Self(
            type: .ptyOutput,
            connectionID: connectionID,
            step: step,
            bytePayload: .init(bytesBase64: Data(bytes).base64EncodedString())
        )
    }

    /// Create a PTY input event from raw bytes.
    public static func ptyInput(connectionID: String, step: Int, bytes: ArraySlice<UInt8>) -> Self {
        Self(
            type: .ptyInput,
            connectionID: connectionID,
            step: step,
            bytePayload: .init(bytesBase64: Data(bytes).base64EncodedString())
        )
    }

    /// Create a tmux exec event.
    public static func tmuxExec(
        connectionID: String,
        step: Int,
        command: String,
        stdout: String,
        stderr: String,
        exitStatus: Int32
    ) -> Self {
        Self(
            type: .tmuxExec,
            connectionID: connectionID,
            step: step,
            execPayload: .init(command: command, stdout: stdout, stderr: stderr, exitStatus: exitStatus)
        )
    }

    /// Create a resize event.
    public static func resize(connectionID: String, step: Int, rows: Int, cols: Int) -> Self {
        Self(type: .resize, connectionID: connectionID, step: step, resizePayload: .init(rows: rows, cols: cols))
    }

    /// Decode base64 bytesBase64 field to raw bytes. Returns nil if not a byte-stream event or base64 is invalid.
    public func decodedBytes() -> [UInt8]? {
        guard type == .ptyOutput || type == .ptyInput else {
            return nil
        }
        guard
            let bytesBase64,
            let data = Data(base64Encoded: bytesBase64)
        else {
            return nil
        }
        return Array(data)
    }
}

/// A complete terminal replay scenario with strict validation.
public struct TerminalReplayScenario: Sendable {
    public var schemaVersion: Int
    public var metadata: TerminalReplayMetadata
    public var events: [TerminalReplayEvent]

    /// Initialize a scenario. Does NOT validate; call `validate()` separately for strict checking.
    public init(
        schemaVersion: Int = 1,
        metadata: TerminalReplayMetadata,
        events: [TerminalReplayEvent]
    ) {
        self.schemaVersion = schemaVersion
        self.metadata = metadata
        self.events = events
    }

    /// Validate the scenario for correctness. Throws if any invariants are violated.
    public func validate() throws {
        try validateSchema()
        try validateMetadata()
        try validateEvents()
        try validateStepOrdering()
    }

    private func validateSchema() throws {
        guard schemaVersion == 1 else {
            throw TerminalReplayError.unsupportedSchemaVersion(schemaVersion)
        }
    }

    private func validateMetadata() throws {
        guard !metadata.scenarioName.isEmpty else {
            throw TerminalReplayError.invalidMetadata("scenarioName is empty")
        }
        guard !metadata.source.isEmpty else {
            throw TerminalReplayError.invalidMetadata("source is empty")
        }
        guard !metadata.capturedAtISO8601.isEmpty else {
            throw TerminalReplayError.invalidMetadata("capturedAtISO8601 is empty")
        }
        let isoTimestamp = metadata.capturedAtISO8601
        let iso8601Formatter = ISO8601DateFormatter()
        iso8601Formatter.formatOptions = [.withInternetDateTime]

        let iso8601FractionalFormatter = ISO8601DateFormatter()
        iso8601FractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        guard
            iso8601Formatter.date(from: isoTimestamp) != nil
            || iso8601FractionalFormatter.date(from: isoTimestamp) != nil
        else {
            throw TerminalReplayError.invalidMetadata("capturedAtISO8601 is not a valid ISO-8601 timestamp")
        }
    }

    private func validateEvents() throws {
        for (index, event) in events.enumerated() {
            try validateEvent(event, index: index)
        }
    }

    private func validateEvent(_ event: TerminalReplayEvent, index: Int) throws {
        guard !event.connectionID.isEmpty else {
            throw TerminalReplayError.invalidConnectionID("empty connectionID at event \(index)")
        }

        guard event.step >= 0 else {
            throw TerminalReplayError.invalidEvent(index, "step is negative: \(event.step)")
        }

        switch event.type {
        case .ptyOutput, .ptyInput:
            guard let bytesBase64 = event.bytesBase64, !bytesBase64.isEmpty else {
                throw TerminalReplayError.invalidPTYBytes(step: event.step, connectionID: event.connectionID, reason: "missing bytesBase64")
            }
            guard Data(base64Encoded: bytesBase64) != nil else {
                throw TerminalReplayError.invalidPTYBytes(step: event.step, connectionID: event.connectionID, reason: "invalid base64")
            }

        case .tmuxExec:
            guard let command = event.command, !command.isEmpty else {
                throw TerminalReplayError.invalidTmuxExec(step: event.step, connectionID: event.connectionID, reason: "missing or empty command")
            }
            guard event.stdout != nil else {
                throw TerminalReplayError.invalidTmuxExec(step: event.step, connectionID: event.connectionID, reason: "missing stdout")
            }
            guard event.stderr != nil else {
                throw TerminalReplayError.invalidTmuxExec(step: event.step, connectionID: event.connectionID, reason: "missing stderr")
            }
            guard event.exitStatus != nil else {
                throw TerminalReplayError.invalidTmuxExec(step: event.step, connectionID: event.connectionID, reason: "missing exitStatus")
            }

        case .resize:
            guard let rows = event.rows, rows > 0 else {
                throw TerminalReplayError.invalidResize(step: event.step, connectionID: event.connectionID, rows: event.rows, cols: event.cols)
            }
            guard let cols = event.cols, cols > 0 else {
                throw TerminalReplayError.invalidResize(step: event.step, connectionID: event.connectionID, rows: event.rows, cols: event.cols)
            }
        }
    }

    private func validateStepOrdering() throws {
        // Check per-connection step uniqueness (steps must not be duplicated within a connection).
        let eventsByConnection = Dictionary(grouping: events, by: { $0.connectionID })
        for (connectionID, connEvents) in eventsByConnection {
            let connSteps = connEvents.map(\.step)
            var seen: Set<Int> = []
            var duplicates: Set<Int> = []

            for step in connSteps where !seen.insert(step).inserted {
                duplicates.insert(step)
            }

            guard duplicates.isEmpty else {
                throw TerminalReplayError.duplicateConnectionSteps(connectionID: connectionID, steps: Array(Set(duplicates)).sorted())
            }
        }

        let globalSteps = events.map(\.step)
        let expectedGlobalSteps = Array(0 ..< events.count)

        // Check global step contiguity.
        guard globalSteps == expectedGlobalSteps else {
            let missing = Set(expectedGlobalSteps).subtracting(globalSteps).sorted()
            throw TerminalReplayError.nonContiguousGlobalSteps(missing: missing)
        }
    }

    /// Filter events by connection ID and optionally by event type.
    public func events(for connectionID: String, type: TerminalReplayEvent.EventType? = nil) -> [TerminalReplayEvent] {
        events.filter { event in
            guard event.connectionID == connectionID else { return false }
            guard let type else { return true }
            return event.type == type
        }
    }

    /// Load a scenario from a JSON file and validate it strictly.
    public static func load(from url: URL) throws -> TerminalReplayScenario {
        do {
            let data = try Data(contentsOf: url)
            let scenario = try JSONDecoder().decode(TerminalReplayScenario.self, from: data)
            try scenario.validate()
            return scenario
        } catch let error as TerminalReplayError {
            throw error
        } catch let error as DecodingError {
            throw TerminalReplayError.jsonError("Failed to decode JSON: \(error)")
        } catch {
            throw TerminalReplayError.fileIOError("Failed to read file: \(error)")
        }
    }

    /// Write the scenario to a JSON file in canonical form (sorted keys, pretty printed).
    public func write(to url: URL) throws {
        try validate()

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            let data = try encoder.encode(self)
            try data.write(to: url, options: .atomic)
        } catch let error as EncodingError {
            throw TerminalReplayError.jsonError("Failed to encode JSON: \(error)")
        } catch {
            throw TerminalReplayError.fileIOError("Failed to write file: \(error)")
        }
    }
}

// MARK: - Codable conformance for TerminalReplayScenario

extension TerminalReplayScenario: Codable {
    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case metadata
        case events
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decode(Int.self, forKey: .schemaVersion)
        metadata = try container.decode(TerminalReplayMetadata.self, forKey: .metadata)
        events = try container.decode([TerminalReplayEvent].self, forKey: .events)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(schemaVersion, forKey: .schemaVersion)
        try container.encode(metadata, forKey: .metadata)
        try container.encode(events, forKey: .events)
    }
}
