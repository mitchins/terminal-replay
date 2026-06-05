import Foundation

public enum TmuxOutputParseError: Error, Sendable, Equatable {
    case invalidFieldCount(expected: Int, got: Int, line: String)
    case invalidInteger(field: String, value: String)
    case invalidBoolean(field: String, value: String)
    case invalidSessionID(String)
    case emptyOutput
}

public struct TmuxSessionSnapshot: Sendable, Equatable {
    public let id: String
    public let name: String
    public let windowCount: Int
    public let attachedClientCount: Int
    public let createdAtEpoch: Int
    public let activityAtEpoch: Int

    public init(
        id: String,
        name: String,
        windowCount: Int,
        attachedClientCount: Int,
        createdAtEpoch: Int,
        activityAtEpoch: Int
    ) {
        self.id = id
        self.name = name
        self.windowCount = windowCount
        self.attachedClientCount = attachedClientCount
        self.createdAtEpoch = createdAtEpoch
        self.activityAtEpoch = activityAtEpoch
    }
}

public struct TmuxWindowSnapshot: Sendable, Equatable {
    public let index: Int
    public let name: String
    public let isActive: Bool
    public let hasBell: Bool
    public let hasActivity: Bool
    public let currentCommand: String?
    public let currentPath: String?

    public init(
        index: Int,
        name: String,
        isActive: Bool,
        hasBell: Bool,
        hasActivity: Bool,
        currentCommand: String?,
        currentPath: String?
    ) {
        self.index = index
        self.name = name
        self.isActive = isActive
        self.hasBell = hasBell
        self.hasActivity = hasActivity
        self.currentCommand = currentCommand
        self.currentPath = currentPath
    }
}

public struct TmuxDisplayProjection: Sendable, Equatable {
    public let sessionName: String?
    public let windowIndex: Int?
    public let windowName: String?
    public let paneID: String?
    public let currentCommand: String?
    public let currentPath: String?

    public init(
        sessionName: String?,
        windowIndex: Int?,
        windowName: String?,
        paneID: String?,
        currentCommand: String?,
        currentPath: String?
    ) {
        self.sessionName = sessionName
        self.windowIndex = windowIndex
        self.windowName = windowName
        self.paneID = paneID
        self.currentCommand = currentCommand
        self.currentPath = currentPath
    }
}

public struct TmuxClientSnapshot: Sendable, Equatable {
    public let width: Int
    public let height: Int
    public let sessionName: String?
    public let isActive: Bool

    public init(width: Int, height: Int, sessionName: String?, isActive: Bool) {
        self.width = width
        self.height = height
        self.sessionName = sessionName
        self.isActive = isActive
    }
}

public enum TmuxCommandBuilder {
    public static func listSessions(separator: String = ":::") -> String {
        let separator = sanitizedSeparator(separator)
        let format = "#{session_id}\(separator)#{session_name}\(separator)#{session_windows}\(separator)#{session_attached}\(separator)#{session_created}\(separator)#{session_activity}"
        return "tmux list-sessions -F \(shellQuoted(format))"
    }

    public static func listWindows(targetSession: String, separator: String = ":::") -> String {
        let separator = sanitizedSeparator(separator)
        let format = "#{window_index}\(separator)#{window_name}\(separator)#{window_active}\(separator)#{window_bell_flag}\(separator)#{window_activity_flag}\(separator)#{pane_current_command}\(separator)#{pane_current_path}"
        return "tmux list-windows -t \(shellQuoted(targetSession)) -F \(shellQuoted(format))"
    }

    public static func displayMessage(targetSession: String? = nil, separator: String = ":::") -> String {
        let separator = sanitizedSeparator(separator)
        let format = "#{session_name}\(separator)#{window_index}\(separator)#{window_name}\(separator)#{pane_id}\(separator)#{pane_current_command}\(separator)#{pane_current_path}"

        if let targetSession {
            return "tmux display-message -p -t \(shellQuoted(targetSession)) \(shellQuoted(format))"
        }

        return "tmux display-message -p \(shellQuoted(format))"
    }

    public static func capturePane(targetPane: String? = nil) -> String {
        if let targetPane {
            return "tmux capture-pane -pS - -E - -t \(shellQuoted(targetPane))"
        }
        return "tmux capture-pane -pS - -E -"
    }

    public static func listClients(separator: String = ":::") -> String {
        let separator = sanitizedSeparator(separator)
        let format = "#{client_width}\(separator)#{client_height}\(separator)#{client_session}\(separator)#{client_active}"
        return "tmux list-clients -F \(shellQuoted(format))"
    }

    public static func shellQuoted(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    fileprivate static func sanitizedSeparator(_ value: String) -> String {
        let sanitizedScalars = value.unicodeScalars.map { allowedSeparatorScalars.contains($0) ? Character($0) : "_" }
        let sanitized = String(sanitizedScalars)
        return sanitized.isEmpty ? ":::" : sanitized
    }

    private static let allowedSeparatorScalars = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:_|.-")
}

public enum TmuxOutputParser {
    public static func parseSessions(_ output: String, separator: String = ":::") throws -> [TmuxSessionSnapshot] {
        let separator = sanitizedSeparator(separator)
        let lines = nonEmptyLines(from: output)
        guard !lines.isEmpty else {
            throw TmuxOutputParseError.emptyOutput
        }

        return try lines.map { line in
            let parts = split(line, separator: separator)
            guard parts.count == 6 else {
                throw TmuxOutputParseError.invalidFieldCount(expected: 6, got: parts.count, line: line)
            }

            let rawID = parts[0]
            guard rawID.starts(with: "$") else {
                throw TmuxOutputParseError.invalidSessionID(rawID)
            }

            let idDigits = String(rawID.dropFirst())
            guard !idDigits.isEmpty, idDigits.allSatisfy(\.isNumber) else {
                throw TmuxOutputParseError.invalidSessionID(rawID)
            }

            return try TmuxSessionSnapshot(
                id: rawID,
                name: parts[1],
                windowCount: parseInt(parts[2], field: "windowCount"),
                attachedClientCount: parseInt(parts[3], field: "attachedClientCount"),
                createdAtEpoch: parseInt(parts[4], field: "createdAtEpoch"),
                activityAtEpoch: parseInt(parts[5], field: "activityAtEpoch")
            )
        }
    }

    public static func parseWindows(_ output: String, separator: String = ":::") throws -> [TmuxWindowSnapshot] {
        let separator = sanitizedSeparator(separator)
        let lines = nonEmptyLines(from: output)
        guard !lines.isEmpty else {
            throw TmuxOutputParseError.emptyOutput
        }

        return try lines.map { line in
            let parts = split(line, separator: separator)

            switch parts.count {
            case 7:
                return try TmuxWindowSnapshot(
                    index: parseInt(parts[0], field: "index"),
                    name: parts[1],
                    isActive: parseBooleanFlag(parts[2], field: "windowActive"),
                    hasBell: parseBooleanFlag(parts[3], field: "windowBellFlag"),
                    hasActivity: parseBooleanFlag(parts[4], field: "windowActivityFlag"),
                    currentCommand: parts[5].nilIfEmpty,
                    currentPath: parts[6].nilIfEmpty
                )
            case 5:
                // Some existing fixtures use an older 5-field projection that omits bell/activity flags.
                return try TmuxWindowSnapshot(
                    index: parseInt(parts[0], field: "index"),
                    name: parts[1],
                    isActive: parseBooleanFlag(parts[2], field: "windowActive"),
                    hasBell: false,
                    hasActivity: false,
                    currentCommand: parts[3].nilIfEmpty,
                    currentPath: parts[4].nilIfEmpty
                )
            default:
                throw TmuxOutputParseError.invalidFieldCount(expected: 7, got: parts.count, line: line)
            }
        }
    }

    public static func parseDisplayMessage(_ output: String, separator: String = ":::") throws -> TmuxDisplayProjection {
        let separator = sanitizedSeparator(separator)
        let trimmed = output.trimmingCharacters(in: .newlines)
        guard !trimmed.isEmpty else {
            throw TmuxOutputParseError.emptyOutput
        }

        let parts = split(trimmed, separator: separator)
        guard parts.count == 6 else {
            throw TmuxOutputParseError.invalidFieldCount(expected: 6, got: parts.count, line: trimmed)
        }

        let rawIndex = parts[1]
        let parsedIndex: Int? = if rawIndex.isEmpty {
            nil
        } else {
            try parseInt(rawIndex, field: "windowIndex")
        }

        return TmuxDisplayProjection(
            sessionName: parts[0].nilIfEmpty,
            windowIndex: parsedIndex,
            windowName: parts[2].nilIfEmpty,
            paneID: parts[3].nilIfEmpty,
            currentCommand: parts[4].nilIfEmpty,
            currentPath: parts[5].nilIfEmpty
        )
    }

    public static func parseClients(_ output: String, separator: String = ":::") throws -> [TmuxClientSnapshot] {
        let separator = sanitizedSeparator(separator)
        let lines = nonEmptyLines(from: output)
        guard !lines.isEmpty else {
            throw TmuxOutputParseError.emptyOutput
        }

        return try lines.map { line in
            let parts = split(line, separator: separator)
            guard parts.count == 4 else {
                throw TmuxOutputParseError.invalidFieldCount(expected: 4, got: parts.count, line: line)
            }

            return try TmuxClientSnapshot(
                width: parseInt(parts[0], field: "clientWidth"),
                height: parseInt(parts[1], field: "clientHeight"),
                sessionName: parts[2].nilIfEmpty,
                isActive: parseBooleanFlag(parts[3], field: "clientActive")
            )
        }
    }

    private static func nonEmptyLines(from output: String) -> [String] {
        output
            .split(whereSeparator: \.isNewline)
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    private static func split(_ line: String, separator: String) -> [String] {
        line.components(separatedBy: separator)
    }

    private static func parseInt(_ value: String, field: String) throws -> Int {
        guard let parsed = Int(value) else {
            throw TmuxOutputParseError.invalidInteger(field: field, value: value)
        }
        return parsed
    }

    private static func parseBooleanFlag(_ value: String, field: String) throws -> Bool {
        switch value {
        case "0":
            return false
        case "1":
            return true
        default:
            throw TmuxOutputParseError.invalidBoolean(field: field, value: value)
        }
    }

    private static func sanitizedSeparator(_ value: String) -> String {
        TmuxCommandBuilder.sanitizedSeparator(value)
    }
}

public struct TmuxWindowUpdate: Sendable, Equatable {
    public let before: TmuxWindowSnapshot
    public let after: TmuxWindowSnapshot

    public init(before: TmuxWindowSnapshot, after: TmuxWindowSnapshot) {
        self.before = before
        self.after = after
    }
}

public struct TmuxWindowDiff: Sendable, Equatable {
    public let added: [TmuxWindowSnapshot]
    public let removed: [TmuxWindowSnapshot]
    public let updated: [TmuxWindowUpdate]
    public let unchanged: [TmuxWindowSnapshot]

    public init(
        added: [TmuxWindowSnapshot],
        removed: [TmuxWindowSnapshot],
        updated: [TmuxWindowUpdate],
        unchanged: [TmuxWindowSnapshot]
    ) {
        self.added = added
        self.removed = removed
        self.updated = updated
        self.unchanged = unchanged
    }
}

public enum TmuxWindowDiffing {
    public static func diff(previous: [TmuxWindowSnapshot], current: [TmuxWindowSnapshot]) -> TmuxWindowDiff {
        let previousByIndex = dictionaryByLastOccurrenceIndex(previous)
        let currentByIndex = dictionaryByLastOccurrenceIndex(current)

        let addedIndices = Set(currentByIndex.keys).subtracting(previousByIndex.keys).sorted()
        let removedIndices = Set(previousByIndex.keys).subtracting(currentByIndex.keys).sorted()
        let sharedIndices = Set(previousByIndex.keys).intersection(currentByIndex.keys).sorted()

        let added = addedIndices.compactMap { currentByIndex[$0] }
        let removed = removedIndices.compactMap { previousByIndex[$0] }

        var updated: [TmuxWindowUpdate] = []
        var unchanged: [TmuxWindowSnapshot] = []

        for index in sharedIndices {
            guard let old = previousByIndex[index], let new = currentByIndex[index] else {
                continue
            }

            if old == new {
                unchanged.append(new)
            } else {
                updated.append(TmuxWindowUpdate(before: old, after: new))
            }
        }

        return TmuxWindowDiff(added: added, removed: removed, updated: updated, unchanged: unchanged)
    }

    private static func dictionaryByLastOccurrenceIndex(_ windows: [TmuxWindowSnapshot]) -> [Int: TmuxWindowSnapshot] {
        var result: [Int: TmuxWindowSnapshot] = [:]
        for window in windows {
            result[window.index] = window
        }
        return result
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}
