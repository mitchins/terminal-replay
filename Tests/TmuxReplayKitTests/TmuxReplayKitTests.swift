import Foundation
import Testing
import TmuxReplayKit

private enum TmuxParserFixtures {
    static let sessionRows = """
    $2:::work:::3:::1:::1710000000:::1710000100
    $1:::infra:::2:::0:::1710000000:::1710000050
    """

    static let windowRows = """
    0:::editor:::1:::0:::1:::vim:::/workspace/src
    1:::build:::0:::1:::0:::make:::/workspace
    """

    static let legacyWindowRows = """
    2:::logs:::0:::tail:::/var/log
    """

    static let displayMessage = "work:::1:::build:::%2:::make:::/workspace"

    static let listClientsRows = """
    80:::24:::work:::1
    120:::40:::infra:::0
    """
}

@Suite("TmuxReplayKit command builders")
struct TmuxReplayKitCommandBuilderTests {
    @Test("command builders produce expected shape")
    func commandBuildersProduceExpectedShape() {
        #expect(TmuxCommandBuilder.listSessions() == "tmux list-sessions -F '#{session_id}:::#{session_name}:::#{session_windows}:::#{session_attached}:::#{session_created}:::#{session_activity}'")
        #expect(TmuxCommandBuilder.listWindows(targetSession: "work") == "tmux list-windows -t 'work' -F '#{window_index}:::#{window_name}:::#{window_active}:::#{window_bell_flag}:::#{window_activity_flag}:::#{pane_current_command}:::#{pane_current_path}'")
        #expect(TmuxCommandBuilder.displayMessage() == "tmux display-message -p '#{session_name}:::#{window_index}:::#{window_name}:::#{pane_id}:::#{pane_current_command}:::#{pane_current_path}'")
        #expect(TmuxCommandBuilder.capturePane() == "tmux capture-pane -pS - -E -")
        #expect(TmuxCommandBuilder.listClients() == "tmux list-clients -F '#{client_width}:::#{client_height}:::#{client_session}:::#{client_active}'")
    }

    @Test("targeted commands shell-quote session and pane names")
    func targetedCommandsShellQuote() {
        let sessionName = "o'hare session"
        let paneID = "%1'2"

        #expect(TmuxCommandBuilder.listWindows(targetSession: sessionName) == "tmux list-windows -t 'o'\\''hare session' -F '#{window_index}:::#{window_name}:::#{window_active}:::#{window_bell_flag}:::#{window_activity_flag}:::#{pane_current_command}:::#{pane_current_path}'")
        #expect(TmuxCommandBuilder.displayMessage(targetSession: sessionName) == "tmux display-message -p -t 'o'\\''hare session' '#{session_name}:::#{window_index}:::#{window_name}:::#{pane_id}:::#{pane_current_command}:::#{pane_current_path}'")
        #expect(TmuxCommandBuilder.capturePane(targetPane: paneID) == "tmux capture-pane -pS - -E - -t '%1'\\''2'")
    }

    @Test("separator is sanitized to safe shape")
    func separatorSanitized() {
        let rawSeparator = "\n:::$"
        let command = TmuxCommandBuilder.listSessions(separator: rawSeparator)
        #expect(command.contains(rawSeparator) == false)
        #expect(command.contains("\n") == false)
        #expect(command.contains("_:::_"))
    }
}

@Suite("TmuxReplayKit output parser")
struct TmuxReplayKitParserTests {
    @Test("parses session rows preserving input order")
    func parsesSessionRows() throws {
        let sessions = try TmuxOutputParser.parseSessions(TmuxParserFixtures.sessionRows)

        #expect(sessions.count == 2)
        #expect(sessions[0].id == "$2")
        #expect(sessions[0].name == "work")
        #expect(sessions[1].id == "$1")
    }

    @Test("builder and parser round-trip with matching separator")
    func builderParserRoundTrip() throws {
        let separator = "|||"
        let command = TmuxCommandBuilder.listSessions(separator: separator)
        #expect(command.contains(separator))

        let rows = [
            "$2\(separator)work\(separator)3\(separator)1\(separator)1710000000\(separator)1710000100",
            "$1\(separator)infra\(separator)2\(separator)0\(separator)1710000000\(separator)1710000050",
        ].joined(separator: "\n")

        let sessions = try TmuxOutputParser.parseSessions(rows, separator: separator)
        #expect(sessions.map(\.id) == ["$2", "$1"])
    }

    @Test("rejects malformed session row field count with exact error")
    func rejectsMalformedSessionRowFieldCount() {
        do {
            _ = try TmuxOutputParser.parseSessions("$1:::broken:::3")
            Issue.record("Expected invalidFieldCount")
        } catch let error as TmuxOutputParseError {
            #expect(error == .invalidFieldCount(expected: 6, got: 3, line: "$1:::broken:::3"))
        } catch {
            Issue.record("Unexpected error type: \(error)")
        }
    }

    @Test("rejects invalid session id values including bare and non-numeric suffixes")
    func rejectsInvalidSessionID() {
        #expect(throws: TmuxOutputParseError.invalidSessionID("session")) {
            _ = try TmuxOutputParser.parseSessions("session:::work:::1:::1:::1:::1")
        }

        #expect(throws: TmuxOutputParseError.invalidSessionID("$")) {
            _ = try TmuxOutputParser.parseSessions("$:::work:::1:::1:::1:::1")
        }

        #expect(throws: TmuxOutputParseError.invalidSessionID("$abc")) {
            _ = try TmuxOutputParser.parseSessions("$abc:::work:::1:::1:::1:::1")
        }

        #expect(throws: TmuxOutputParseError.invalidSessionID("$1a")) {
            _ = try TmuxOutputParser.parseSessions("$1a:::work:::1:::1:::1:::1")
        }
    }

    @Test("parses 7-field window rows with alert flags")
    func parsesSevenFieldWindows() throws {
        let windows = try TmuxOutputParser.parseWindows(TmuxParserFixtures.windowRows, separator: ":::")

        #expect(windows.count == 2)
        #expect(windows[0].name == "editor")
        #expect(windows[0].hasBell == false)
        #expect(windows[0].hasActivity == true)
        #expect(windows[1].hasBell == true)
        #expect(windows[1].hasActivity == false)
    }

    @Test("parses legacy 5-field window rows")
    func parsesLegacyFiveFieldWindows() throws {
        let windows = try TmuxOutputParser.parseWindows(TmuxParserFixtures.legacyWindowRows, separator: ":::")

        #expect(windows.count == 1)
        #expect(windows[0].index == 2)
        #expect(windows[0].name == "logs")
        #expect(windows[0].isActive == false)
        #expect(windows[0].currentCommand == "tail")
        #expect(windows[0].currentPath == "/var/log")
        #expect(windows[0].hasBell == false)
        #expect(windows[0].hasActivity == false)
    }

    @Test("parses display-message projection")
    func parsesDisplayMessage() throws {
        let projection = try TmuxOutputParser.parseDisplayMessage(TmuxParserFixtures.displayMessage, separator: ":::")

        #expect(projection.sessionName == "work")
        #expect(projection.windowIndex == 1)
        #expect(projection.windowName == "build")
        #expect(projection.paneID == "%2")
    }

    @Test("display-message rejects invalid numeric window index")
    func displayMessageRejectsInvalidWindowIndex() {
        #expect(throws: TmuxOutputParseError.invalidInteger(field: "windowIndex", value: "NaN")) {
            _ = try TmuxOutputParser.parseDisplayMessage("work:::NaN:::build:::%2:::make:::/workspace", separator: ":::")
        }
    }

    @Test("parses list-clients rows")
    func parsesListClientsRows() throws {
        let clients = try TmuxOutputParser.parseClients(TmuxParserFixtures.listClientsRows, separator: ":::")

        #expect(clients.count == 2)
        #expect(clients[0].width == 80)
        #expect(clients[0].height == 24)
        #expect(clients[0].sessionName == "work")
        #expect(clients[0].isActive == true)
    }

    @Test("parsers return emptyOutput on empty input")
    func parsersReturnEmptyOutputOnEmptyInput() {
        #expect(throws: TmuxOutputParseError.emptyOutput) { _ = try TmuxOutputParser.parseSessions("") }
        #expect(throws: TmuxOutputParseError.emptyOutput) { _ = try TmuxOutputParser.parseWindows("", separator: ":::") }
        #expect(throws: TmuxOutputParseError.emptyOutput) { _ = try TmuxOutputParser.parseClients("", separator: ":::") }
        #expect(throws: TmuxOutputParseError.emptyOutput) { _ = try TmuxOutputParser.parseDisplayMessage("", separator: ":::") }
    }

    @Test("sessions windows and clients reject invalid integer fields")
    func sessionsWindowsAndClientsRejectInvalidIntegers() {
        #expect(throws: TmuxOutputParseError.invalidInteger(field: "windowCount", value: "x")) {
            _ = try TmuxOutputParser.parseSessions("$1:::work:::x:::1:::1:::1")
        }

        #expect(throws: TmuxOutputParseError.invalidInteger(field: "index", value: "x")) {
            _ = try TmuxOutputParser.parseWindows("x:::editor:::1:::0:::0:::vim:::/workspace", separator: ":::")
        }

        #expect(throws: TmuxOutputParseError.invalidInteger(field: "clientWidth", value: "x")) {
            _ = try TmuxOutputParser.parseClients("x:::24:::work:::1", separator: ":::")
        }
    }

    @Test("windows and clients reject invalid boolean flags")
    func windowsAndClientsRejectInvalidBooleanFlags() {
        #expect(throws: TmuxOutputParseError.invalidBoolean(field: "windowActive", value: "2")) {
            _ = try TmuxOutputParser.parseWindows("0:::editor:::2:::0:::0:::vim:::/workspace", separator: ":::")
        }

        #expect(throws: TmuxOutputParseError.invalidBoolean(field: "clientActive", value: "yes")) {
            _ = try TmuxOutputParser.parseClients("80:::24:::work:::yes", separator: ":::")
        }
    }

    @Test("separator collision in field value is rejected with invalid field count across parsers")
    func separatorCollisionRejected() {
        do {
            _ = try TmuxOutputParser.parseWindows("0:::name:::1:::0:::0:::cmd:::path:::extra", separator: ":::")
            Issue.record("Expected windows invalidFieldCount")
        } catch let error as TmuxOutputParseError {
            #expect(error == .invalidFieldCount(expected: 7, got: 8, line: "0:::name:::1:::0:::0:::cmd:::path:::extra"))
        } catch {
            Issue.record("Unexpected windows error type: \(error)")
        }

        do {
            _ = try TmuxOutputParser.parseSessions("$1:::wo:::rk:::1:::1:::1:::1")
            Issue.record("Expected sessions invalidFieldCount")
        } catch let error as TmuxOutputParseError {
            #expect(error == .invalidFieldCount(expected: 6, got: 7, line: "$1:::wo:::rk:::1:::1:::1:::1"))
        } catch {
            Issue.record("Unexpected sessions error type: \(error)")
        }

        do {
            _ = try TmuxOutputParser.parseClients("80:::24:::wo:::rk:::1", separator: ":::")
            Issue.record("Expected clients invalidFieldCount")
        } catch let error as TmuxOutputParseError {
            #expect(error == .invalidFieldCount(expected: 4, got: 5, line: "80:::24:::wo:::rk:::1"))
        } catch {
            Issue.record("Unexpected clients error type: \(error)")
        }

        do {
            _ = try TmuxOutputParser.parseDisplayMessage("work:::1:::wi:::ndow:::%2:::make:::/workspace", separator: ":::")
            Issue.record("Expected display invalidFieldCount")
        } catch let error as TmuxOutputParseError {
            #expect(error == .invalidFieldCount(expected: 6, got: 7, line: "work:::1:::wi:::ndow:::%2:::make:::/workspace"))
        } catch {
            Issue.record("Unexpected display error type: \(error)")
        }
    }

    @Test("field values preserve surrounding whitespace")
    func fieldWhitespacePreserved() throws {
        let windows = try TmuxOutputParser.parseWindows("0:::name:::1:::0:::0::: cmd ::: /path/with-space ", separator: ":::")
        #expect(windows[0].currentCommand == " cmd ")
        #expect(windows[0].currentPath == " /path/with-space ")
    }

    @Test("display-message allows empty window index as nil")
    func displayMessageAllowsEmptyWindowIndex() throws {
        let projection = try TmuxOutputParser.parseDisplayMessage("work::::::build:::%2:::make:::/workspace", separator: ":::")
        #expect(projection.windowIndex == nil)
    }

    @Test("parser determinism on same input")
    func parserDeterminism() throws {
        let run1 = try TmuxOutputParser.parseWindows(TmuxParserFixtures.windowRows, separator: ":::")
        let run2 = try TmuxOutputParser.parseWindows(TmuxParserFixtures.windowRows, separator: ":::")

        #expect(run1 == run2)
    }
}

@Suite("TmuxReplayKit diff helpers")
struct TmuxReplayKitDiffTests {
    @Test("window diff reports added removed updated unchanged deterministically")
    func windowDiffReportsChanges() {
        let previous = [
            TmuxWindowSnapshot(index: 0, name: "editor", isActive: true, hasBell: false, hasActivity: false, currentCommand: "vim", currentPath: "/workspace/src"),
            TmuxWindowSnapshot(index: 1, name: "build", isActive: false, hasBell: false, hasActivity: false, currentCommand: "make", currentPath: "/workspace"),
        ]

        let current = [
            TmuxWindowSnapshot(index: 0, name: "editor", isActive: false, hasBell: false, hasActivity: true, currentCommand: "vim", currentPath: "/workspace/src"),
            TmuxWindowSnapshot(index: 2, name: "logs", isActive: true, hasBell: true, hasActivity: false, currentCommand: "tail", currentPath: "/var/log"),
        ]

        let diff = TmuxWindowDiffing.diff(previous: previous, current: current)

        #expect(diff.added.map(\.index) == [2])
        #expect(diff.removed.map(\.index) == [1])
        #expect(diff.updated.map(\.after.index) == [0])
        #expect(diff.unchanged.isEmpty)
    }

    @Test("window diff determinism")
    func windowDiffDeterminism() {
        let previous = [
            TmuxWindowSnapshot(index: 1, name: "a", isActive: false, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
        ]
        let current = [
            TmuxWindowSnapshot(index: 1, name: "a", isActive: false, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
        ]

        let run1 = TmuxWindowDiffing.diff(previous: previous, current: current)
        let run2 = TmuxWindowDiffing.diff(previous: previous, current: current)

        #expect(run1 == run2)
        #expect(run1.unchanged.map(\.index) == [1])
    }

    @Test("window diff handles duplicate indices deterministically using last occurrence")
    func windowDiffHandlesDuplicateIndices() {
        let previous = [
            TmuxWindowSnapshot(index: 0, name: "editor-old", isActive: false, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
            TmuxWindowSnapshot(index: 0, name: "editor", isActive: true, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
        ]
        let current = [
            TmuxWindowSnapshot(index: 0, name: "editor-shadow", isActive: false, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
            TmuxWindowSnapshot(index: 0, name: "editor", isActive: true, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
        ]

        let diff = TmuxWindowDiffing.diff(previous: previous, current: current)

        #expect(diff.updated.isEmpty)
        #expect(diff.added.isEmpty)
        #expect(diff.removed.isEmpty)
        #expect(diff.unchanged.count == 1)
        #expect(diff.unchanged[0].name == "editor")
    }

    @Test("window diff ordering is index-sorted for added removed and updated")
    func windowDiffOrderingIsIndexSorted() {
        let previous = [
            TmuxWindowSnapshot(index: 4, name: "w4-old", isActive: false, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
            TmuxWindowSnapshot(index: 1, name: "w1", isActive: false, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
            TmuxWindowSnapshot(index: 3, name: "w3-old", isActive: false, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
        ]

        let current = [
            TmuxWindowSnapshot(index: 0, name: "w0", isActive: false, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
            TmuxWindowSnapshot(index: 1, name: "w1", isActive: false, hasBell: false, hasActivity: false, currentCommand: nil, currentPath: nil),
            TmuxWindowSnapshot(index: 3, name: "w3-new", isActive: true, hasBell: true, hasActivity: false, currentCommand: nil, currentPath: nil),
        ]

        let diff = TmuxWindowDiffing.diff(previous: previous, current: current)

        #expect(diff.added.map(\.index) == [0])
        #expect(diff.removed.map(\.index) == [4])
        #expect(diff.updated.map(\.after.index) == [3])
        #expect(diff.unchanged.map(\.index) == [1])
    }
}
