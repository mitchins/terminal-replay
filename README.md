# terminal-replay

A Swift library for stubbing, replaying, and testing terminal/ssh sessions, with tmux-aware parsing and command helpers.

## Included products

- `TerminalReplayCore`: protocol-agnostic replay models, runtime orchestration, validation, and codec helpers.
- `TmuxReplayKit`: tmux command builders, output parsing, and session/window diff helpers built on top of `TerminalReplayCore`.

## Package usage

```swift
import TerminalReplayCore
import TmuxReplayKit
```

Use these packages directly from:

```swift
.package(url: "https://github.com/mitchins/terminal-replay.git", from: "0.1.0")
```

## Testing

Run:

```bash
swift test
```

## CI

GitHub Actions is configured with pinned action SHAs and SonarCloud scanning for `mitchins_terminal-replay`.
