import Foundation
import TerminalReplayCore
import Testing

@Suite("TerminalReplayCore validation")
struct TerminalReplayCoreValidationTests {
    @Test("valid scenario with contiguous steps passes validation")
    func validScenarioPassesValidation() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("hello".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 1, bytes: Array("world".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        try scenario.validate()
    }

    @Test("empty scenarioName is rejected")
    func emptyScenarioNameRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let scenario = TerminalReplayScenario(metadata: metadata, events: [])

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("empty source is rejected")
    func emptySourceRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let scenario = TerminalReplayScenario(metadata: metadata, events: [])

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("empty capturedAtISO8601 is rejected")
    func emptyCapturedAtRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: ""
        )
        let scenario = TerminalReplayScenario(metadata: metadata, events: [])

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("unsupported schema version is rejected")
    func unsupportedSchemaVersionRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let scenario = TerminalReplayScenario(schemaVersion: 99, metadata: metadata, events: [])

        #expect(throws: TerminalReplayError.unsupportedSchemaVersion(99)) {
            try scenario.validate()
        }
    }

    @Test("empty connectionID is rejected")
    func emptyConnectionIDRejected() {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent(
                type: .ptyOutput,
                connectionID: "",
                step: 0,
                bytePayload: .init(bytesBase64: Data("test".utf8).base64EncodedString())
            ),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("negative step is rejected")
    func negativeStepRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent(
                type: .ptyOutput,
                connectionID: "conn-a",
                step: -1,
                bytePayload: .init(bytesBase64: Data("test".utf8).base64EncodedString())
            ),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("ptyOutput event missing bytesBase64 is rejected")
    func ptyOutputMissingBytesRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent(
                type: .ptyOutput,
                connectionID: "conn-a",
                step: 0,
                bytePayload: .init(bytesBase64: nil)
            ),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("ptyOutput event with invalid base64 is rejected")
    func ptyOutputInvalidBase64Rejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent(
                type: .ptyOutput,
                connectionID: "conn-a",
                step: 0,
                bytePayload: .init(bytesBase64: "not-valid-base64!!!")
            ),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("tmuxExec event missing command is rejected")
    func tmuxExecMissingCommandRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent(
                type: .tmuxExec,
                connectionID: "conn-a",
                step: 0,
                execPayload: .init(command: nil, stdout: "", stderr: "", exitStatus: 0)
            ),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("tmuxExec event missing stdout is rejected")
    func tmuxExecMissingStdoutRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent(
                type: .tmuxExec,
                connectionID: "conn-a",
                step: 0,
                execPayload: .init(command: "tmux list-sessions", stdout: nil, stderr: "", exitStatus: 0)
            ),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("tmuxExec event missing stderr is rejected")
    func tmuxExecMissingStderrRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent(
                type: .tmuxExec,
                connectionID: "conn-a",
                step: 0,
                execPayload: .init(command: "tmux list-sessions", stdout: "", stderr: nil, exitStatus: 0)
            ),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("tmuxExec event missing exitStatus is rejected")
    func tmuxExecMissingExitStatusRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent(
                type: .tmuxExec,
                connectionID: "conn-a",
                step: 0,
                execPayload: .init(command: "tmux list-sessions", stdout: "", stderr: "", exitStatus: nil)
            ),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("resize event with zero or missing rows is rejected")
    func resizeInvalidRowsRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent(
                type: .resize,
                connectionID: "conn-a",
                step: 0,
                resizePayload: .init(rows: 0, cols: 100)
            ),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("resize event with zero or missing cols is rejected")
    func resizeInvalidColsRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent(
                type: .resize,
                connectionID: "conn-a",
                step: 0,
                resizePayload: .init(rows: 30, cols: 0)
            ),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("non-contiguous global steps are rejected")
    func nonContiguousGlobalStepsRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("a".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 1, bytes: Array("b".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 3, bytes: Array("c".utf8)[...]), // skip 2
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("duplicate per-connection steps are rejected")
    func duplicateConnectionStepsRejected() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("a".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 1, bytes: Array("b".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 1, bytes: Array("c".utf8)[...]), // duplicate step 1
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        #expect(throws: TerminalReplayError.self) {
            try scenario.validate()
        }
    }

    @Test("multi-connection ordering is independently validated per connection")
    func multiConnectionOrderingIndependent() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        // Global steps must be contiguous 0,1,2,3 but connections can interleave
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("a0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 1, bytes: Array("b0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 2, bytes: Array("a1".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 3, bytes: Array("b1".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        try scenario.validate()

        #expect(scenario.events(for: "conn-a").count == 2)
        #expect(scenario.events(for: "conn-b").count == 2)
    }
}

@Suite("TerminalReplayCore codec")
struct TerminalReplayCoreCodecTests {
    private func makeTempURL(prefix: String) -> URL {
        URL(filePath: NSTemporaryDirectory())
            .appendingPathComponent("\(prefix)-\(UUID().uuidString).json")
    }

    @Test("scenario round-trip preserves identity")
    func roundTripPreservesIdentity() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "roundtrip-test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T12:34:56Z",
            tmuxVersion: "3.3",
            terminal: "xterm-256color",
            notes: "test fixture"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("hello\u{1b}[31mRED\u{1b}[0m".utf8)[...]),
            TerminalReplayEvent.tmuxExec(
                connectionID: "conn-a",
                step: 1,
                command: "tmux list-sessions",
                stdout: "$0:::work:::2:::1:::1710000000:::1710000100\n",
                stderr: "",
                exitStatus: 0
            ),
            TerminalReplayEvent.resize(connectionID: "conn-a", step: 2, rows: 30, cols: 120),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        try scenario.validate()

        // Write and read back
        let tempURL = makeTempURL(prefix: "test-roundtrip")
        defer { try? FileManager.default.removeItem(at: tempURL) }
        try scenario.write(to: tempURL)
        let loaded = try TerminalReplayScenario.load(from: tempURL)

        // Verify identity
        #expect(loaded.schemaVersion == scenario.schemaVersion)
        #expect(loaded.metadata.scenarioName == scenario.metadata.scenarioName)
        #expect(loaded.metadata.source == scenario.metadata.source)
        #expect(loaded.metadata.capturedAtISO8601 == scenario.metadata.capturedAtISO8601)
        #expect(loaded.metadata.tmuxVersion == scenario.metadata.tmuxVersion)
        #expect(loaded.metadata.terminal == scenario.metadata.terminal)
        #expect(loaded.metadata.notes == scenario.metadata.notes)
        #expect(loaded.events.count == scenario.events.count)

        for (i, (loadedEvent, originalEvent)) in zip(loaded.events, scenario.events).enumerated() {
            #expect(loadedEvent.type == originalEvent.type, "event \(i) type mismatch")
            #expect(loadedEvent.connectionID == originalEvent.connectionID, "event \(i) connectionID mismatch")
            #expect(loadedEvent.step == originalEvent.step, "event \(i) step mismatch")
            #expect(loadedEvent.bytesBase64 == originalEvent.bytesBase64, "event \(i) bytesBase64 mismatch")
            #expect(loadedEvent.command == originalEvent.command, "event \(i) command mismatch")
            #expect(loadedEvent.stdout == originalEvent.stdout, "event \(i) stdout mismatch")
            #expect(loadedEvent.stderr == originalEvent.stderr, "event \(i) stderr mismatch")
            #expect(loadedEvent.exitStatus == originalEvent.exitStatus, "event \(i) exitStatus mismatch")
            #expect(loadedEvent.rows == originalEvent.rows, "event \(i) rows mismatch")
            #expect(loadedEvent.cols == originalEvent.cols, "event \(i) cols mismatch")
        }
    }

    @Test("canonical encoding produces deterministic output")
    func canonicalEncodingDeterministic() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("test".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        // Encode twice
        let tempURL1 = makeTempURL(prefix: "test-canonical-1")
        let tempURL2 = makeTempURL(prefix: "test-canonical-2")
        defer {
            try? FileManager.default.removeItem(at: tempURL1)
            try? FileManager.default.removeItem(at: tempURL2)
        }
        try scenario.write(to: tempURL1)
        try scenario.write(to: tempURL2)

        let data1 = try Data(contentsOf: tempURL1)
        let data2 = try Data(contentsOf: tempURL2)

        #expect(data1 == data2, "canonical encoding is not deterministic")
    }

    @Test("chunk-boundary preservation through decode/encode")
    func chunkBoundaryPreservedThroughCodec() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "chunk-test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let chunk1 = Array("line1\n".utf8)
        let chunk2 = Array("line2\n".utf8)
        let chunk3 = Array("line3\n".utf8)
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: chunk1[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 1, bytes: chunk2[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 2, bytes: chunk3[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        let tempURL = makeTempURL(prefix: "test-chunks")
        defer { try? FileManager.default.removeItem(at: tempURL) }
        try scenario.write(to: tempURL)
        let loaded = try TerminalReplayScenario.load(from: tempURL)

        // Verify each chunk is preserved separately
        #expect(loaded.events.count == 3)
        #expect(loaded.events[0].decodedBytes() == chunk1)
        #expect(loaded.events[1].decodedBytes() == chunk2)
        #expect(loaded.events[2].decodedBytes() == chunk3)
    }
}
