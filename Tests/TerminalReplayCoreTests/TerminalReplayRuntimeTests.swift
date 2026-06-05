import Foundation
import TerminalReplayCore
import Testing

@Suite("TerminalReplayRuntime deterministic replay")
struct TerminalReplayRuntimeTests {
    private func assertEventsEqual(_ lhs: TerminalReplayEvent, _ rhs: TerminalReplayEvent) {
        #expect(lhs.type == rhs.type)
        #expect(lhs.connectionID == rhs.connectionID)
        #expect(lhs.step == rhs.step)
        #expect(lhs.bytesBase64 == rhs.bytesBase64)
        #expect(lhs.command == rhs.command)
        #expect(lhs.stdout == rhs.stdout)
        #expect(lhs.stderr == rhs.stderr)
        #expect(lhs.exitStatus == rhs.exitStatus)
        #expect(lhs.rows == rhs.rows)
        #expect(lhs.cols == rhs.cols)
    }

    @Test("runtime initializes with valid scenario")
    func runtimeInitializesWithValidScenario() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("hello".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        let runtime = try TerminalReplayRuntime(scenario: scenario)
        #expect(runtime != nil)
    }

    @Test("runtime rejects invalid scenario")
    func runtimeRejectsInvalidScenario() {
        let metadata = TerminalReplayMetadata(
            scenarioName: "",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let scenario = TerminalReplayScenario(metadata: metadata, events: [])

        #expect(throws: TerminalReplayError.self) {
            try TerminalReplayRuntime(scenario: scenario)
        }
    }

    @Test("runtime provides per-connection streams")
    func runtimeProvidesPerConnectionStreams() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("a".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 1, bytes: Array("b".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 2, bytes: Array("c".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        let streamA = runtime.stream(for: "conn-a")
        let streamB = runtime.stream(for: "conn-b")
        let streamNone = runtime.stream(for: "conn-nonexistent")

        #expect(streamA != nil)
        #expect(streamB != nil)
        #expect(streamNone == nil)
    }

    @Test("runtime delivers events in global step order")
    func runtimeDeliversEventsInGlobalStepOrder() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 1, bytes: Array("1".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 2, bytes: Array("2".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var recordedSteps: [Int] = []
        let streamA = try #require(runtime.stream(for: "conn-a"))
        streamA.onEvent { event in
            recordedSteps.append(event.step)
        }

        try runtime.replayToCompletion()

        #expect(recordedSteps == [0, 2])
    }

    @Test("runtime delivers per-connection events in per-connection step order")
    func runtimeDeliversPerConnectionEventsInOrder() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        // Global order: 0(a), 1(b), 2(a), 3(b), 4(a)
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("a0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 1, bytes: Array("b0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 2, bytes: Array("a1".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 3, bytes: Array("b1".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 4, bytes: Array("a2".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var recordedA: [String] = []
        var recordedB: [String] = []

        let streamA = try #require(runtime.stream(for: "conn-a"))
        streamA.onEvent { event in
            if let bytes = event.decodedBytes() {
                if let decoded = String(bytes: bytes, encoding: .utf8) {
                    recordedA.append(decoded)
                }
            }
        }

        let streamB = try #require(runtime.stream(for: "conn-b"))
        streamB.onEvent { event in
            if let bytes = event.decodedBytes() {
                if let decoded = String(bytes: bytes, encoding: .utf8) {
                    recordedB.append(decoded)
                }
            }
        }

        try runtime.replayToCompletion()

        #expect(recordedA == ["a0", "a1", "a2"])
        #expect(recordedB == ["b0", "b1"])
    }

    @Test("runtime late attachment starts at step N+1")
    func runtimeLateAttachmentStartsAtNextStep() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("early".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 1, bytes: Array("late".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var recorded: [String] = []

        // Advance one step, then attach consumer
        let hasMore = runtime.advanceOneStep()
        #expect(hasMore == true)

        let stream = try #require(runtime.stream(for: "conn-a"))
        stream.onEvent { event in
            if let bytes = event.decodedBytes() {
                if let decoded = String(bytes: bytes, encoding: .utf8) {
                    recorded.append(decoded)
                }
            }
        }

        // Continue replay.
        while runtime.advanceOneStep() {}

        // Handler attached after step 0 only sees step 1 and beyond.
        #expect(recorded == ["late"])
    }

    @Test("runtime advances one global event per step")
    func runtimeAdvancesOneGlobalEventPerStep() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("step0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 1, bytes: Array("step1".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 2, bytes: Array("step2".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var eventCounts: [Int] = []
        let stream = try #require(runtime.stream(for: "conn-a"))
        stream.onEvent { _ in
            eventCounts.append(1)
        }

        // Step 0
        #expect(runtime.step == -1)
        #expect(runtime.advanceOneStep() == true)
        #expect(runtime.step == 0)
        #expect(eventCounts.count == 1)

        // Step 1
        #expect(runtime.advanceOneStep() == true)
        #expect(runtime.step == 1)
        #expect(eventCounts.count == 2)

        // Step 2
        #expect(runtime.advanceOneStep() == true)
        #expect(runtime.step == 2)
        #expect(eventCounts.count == 3)

        // Exhausted
        #expect(runtime.advanceOneStep() == false)
        #expect(runtime.step == 2)
    }

    @Test("runtime replay determinism under sequential advancement")
    func runtimeReplayDeterminismSequential() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "determinism-test",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("hello".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 1, bytes: Array("world".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 2, bytes: Array("!".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)

        // First run
        let runtime1 = try TerminalReplayRuntime(scenario: scenario)
        var sequence1: [String] = []
        let r1streamA = try #require(runtime1.stream(for: "conn-a"))
        r1streamA.onEvent { event in
            sequence1.append("\(event.connectionID):\(event.step)")
        }
        let r1streamB = try #require(runtime1.stream(for: "conn-b"))
        r1streamB.onEvent { event in
            sequence1.append("\(event.connectionID):\(event.step)")
        }
        try runtime1.replayToCompletion()

        // Second run with identical scenario
        let runtime2 = try TerminalReplayRuntime(scenario: scenario)
        var sequence2: [String] = []
        let r2streamA = try #require(runtime2.stream(for: "conn-a"))
        r2streamA.onEvent { event in
            sequence2.append("\(event.connectionID):\(event.step)")
        }
        let r2streamB = try #require(runtime2.stream(for: "conn-b"))
        r2streamB.onEvent { event in
            sequence2.append("\(event.connectionID):\(event.step)")
        }
        try runtime2.replayToCompletion()

        #expect(sequence1 == sequence2)
    }

    @Test("runtime rejects re-entrant advance from handler without corrupting state")
    func runtimeRejectsReentrantAdvanceFromHandler() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "reentrant-guard",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("first".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 1, bytes: Array("second".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var observed: [String] = []
        var nestedCallResult: Bool?

        let streamA = try #require(runtime.stream(for: "conn-a"))
        streamA.onEvent { event in
            if let bytes = event.decodedBytes() {
                if let decoded = String(bytes: bytes, encoding: .utf8) {
                    observed.append(decoded)
                }
            }

            if event.step == 0 {
                nestedCallResult = runtime.advanceOneStep()
                #expect(runtime.step == 0)
            }
        }

        #expect(runtime.advanceOneStep() == true)
        #expect(nestedCallResult == false)
        #expect(runtime.step == 0)

        #expect(runtime.advanceOneStep() == true)
        #expect(runtime.step == 1)
        #expect(observed == ["first", "second"])
    }

    @Test("runtime preserves exact event payloads through delivery")
    func runtimePreservesExactPayloads() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "payload-preservation",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("out".utf8)[...]),
            TerminalReplayEvent.ptyInput(connectionID: "conn-a", step: 1, bytes: Array("in".utf8)[...]),
            TerminalReplayEvent.tmuxExec(
                connectionID: "conn-a",
                step: 2,
                command: "printf hi",
                stdout: "hi",
                stderr: "",
                exitStatus: 0
            ),
            TerminalReplayEvent.resize(connectionID: "conn-a", step: 3, rows: 40, cols: 132),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var delivered: [TerminalReplayEvent] = []
        let streamA = try #require(runtime.stream(for: "conn-a"))
        streamA.onEvent { event in
            delivered.append(event)
        }

        try runtime.replayToCompletion()

        #expect(delivered.count == events.count)
        for idx in events.indices {
            assertEventsEqual(delivered[idx], events[idx])
        }
    }

    @Test("runtime attachment during step N starts receiving at step N+1")
    func runtimeAttachmentDuringStepStartsAtNextStep() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "attachment-boundary",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("s0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 1, bytes: Array("s1".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 2, bytes: Array("s2".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var primary: [String] = []
        var late: [String] = []
        let stream = try #require(runtime.stream(for: "conn-a"))

        stream.onEvent { event in
            if let bytes = event.decodedBytes() {
                if let decoded = String(bytes: bytes, encoding: .utf8) {
                    primary.append(decoded)
                }
            }

            if event.step == 0 {
                stream.onEvent { nestedEvent in
                    if let nestedBytes = nestedEvent.decodedBytes() {
                        if let decoded = String(bytes: nestedBytes, encoding: .utf8) {
                            late.append(decoded)
                        }
                    }
                }
            }
        }

        try runtime.replayToCompletion()

        #expect(primary == ["s0", "s1", "s2"])
        #expect(late == ["s1", "s2"])
    }

    @Test("runtime step advancement is atomic against nested next-step delivery")
    func runtimeStepAdvancementIsAtomicAgainstNestedDelivery() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "atomic-nested-delivery",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("a0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 1, bytes: Array("b1".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var sawConnB = false
        var nestedAdvanceResult: Bool?
        var sequence: [String] = []

        let streamA = try #require(runtime.stream(for: "conn-a"))
        streamA.onEvent { _ in
            sequence.append("conn-a-step0")
            nestedAdvanceResult = runtime.advanceOneStep()
            #expect(sawConnB == false)
            #expect(runtime.step == 0)
        }

        let streamB = try #require(runtime.stream(for: "conn-b"))
        streamB.onEvent { _ in
            sawConnB = true
            sequence.append("conn-b-step1")
        }

        #expect(runtime.advanceOneStep() == true)
        #expect(nestedAdvanceResult == false)
        #expect(sawConnB == false)
        #expect(runtime.step == 0)

        #expect(runtime.advanceOneStep() == true)
        #expect(sawConnB == true)
        #expect(sequence == ["conn-a-step0", "conn-b-step1"])
    }
}

@Suite("TerminalReplayRuntime multi-connection orchestration")
struct TerminalReplayRuntimeMultiConnectionTests {
    @Test("runtime orchestrates independent connections without cross-connection coupling")
    func runtimeOrchestratorsIndependentConnections() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "multi-conn",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        // Three connections interleaved: step 0(a), 1(b), 2(c), 3(a), 4(b), 5(c)
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("a0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 1, bytes: Array("b0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-c", step: 2, bytes: Array("c0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 3, bytes: Array("a1".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 4, bytes: Array("b1".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-c", step: 5, bytes: Array("c1".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var countA = 0, countB = 0, countC = 0
        let streamA = try #require(runtime.stream(for: "conn-a"))
        let streamB = try #require(runtime.stream(for: "conn-b"))
        let streamC = try #require(runtime.stream(for: "conn-c"))
        streamA.onEvent { _ in countA += 1 }
        streamB.onEvent { _ in countB += 1 }
        streamC.onEvent { _ in countC += 1 }

        try runtime.replayToCompletion()

        // Each connection received exactly 2 events
        #expect(countA == 2)
        #expect(countB == 2)
        #expect(countC == 2)
    }

    @Test("runtime enforces cross-connection isolation with negative assertions")
    func runtimeEnforcesCrossConnectionIsolation() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "isolation-negative",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("a0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 1, bytes: Array("b0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 2, bytes: Array("a1".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-b", step: 3, bytes: Array("b1".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var mismatchesA = 0
        var mismatchesB = 0
        var seenA = 0
        var seenB = 0

        let streamA = try #require(runtime.stream(for: "conn-a"))
        streamA.onEvent { event in
            seenA += 1
            if event.connectionID != "conn-a" {
                mismatchesA += 1
            }
        }

        let streamB = try #require(runtime.stream(for: "conn-b"))
        streamB.onEvent { event in
            seenB += 1
            if event.connectionID != "conn-b" {
                mismatchesB += 1
            }
        }

        try runtime.replayToCompletion()

        #expect(seenA == 2)
        #expect(seenB == 2)
        #expect(mismatchesA == 0)
        #expect(mismatchesB == 0)
    }

    @Test("runtime handles single-connection scenario")
    func runtimeHandlesSingleConnectionScenario() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "single-conn",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("0".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 1, bytes: Array("1".utf8)[...]),
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 2, bytes: Array("2".utf8)[...]),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var recorded: [Int] = []
        let streamA = try #require(runtime.stream(for: "conn-a"))
        streamA.onEvent { event in
            recorded.append(event.step)
        }

        try runtime.replayToCompletion()

        #expect(recorded == [0, 1, 2])
    }

    @Test("runtime handles event types: ptyOutput, tmuxExec, resize")
    func runtimeHandlesMultipleEventTypes() throws {
        let metadata = TerminalReplayMetadata(
            scenarioName: "mixed-events",
            source: "synthetic",
            capturedAtISO8601: "2026-05-16T00:00:00Z"
        )
        let events = [
            TerminalReplayEvent.ptyOutput(connectionID: "conn-a", step: 0, bytes: Array("output".utf8)[...]),
            TerminalReplayEvent.tmuxExec(
                connectionID: "conn-a",
                step: 1,
                command: "echo hello",
                stdout: "hello\n",
                stderr: "",
                exitStatus: 0
            ),
            TerminalReplayEvent.resize(connectionID: "conn-a", step: 2, rows: 30, cols: 120),
        ]
        let scenario = TerminalReplayScenario(metadata: metadata, events: events)
        let runtime = try TerminalReplayRuntime(scenario: scenario)

        var eventTypes: [TerminalReplayEvent.EventType] = []
        let streamA = try #require(runtime.stream(for: "conn-a"))
        streamA.onEvent { event in
            eventTypes.append(event.type)
        }

        try runtime.replayToCompletion()

        #expect(eventTypes == [.ptyOutput, .tmuxExec, .resize])
    }
}
