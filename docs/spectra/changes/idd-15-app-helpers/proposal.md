## Problem

The list shows a "System" (「系統」) group that is far too large. The page processes of a browser and the XPC helpers of apps count to it, so nobody can tell which app uses the memory, and the browser itself looks small. On one Mac (measured, macOS 27.4), 22.5 GB of the 27.2 GB that could be read in "System" belonged to apps.

## Root Cause

`Origins.origin` in `Sources/ResourceMonitorCore/Groups.swift` looks for an app only in the path of a program and of its parents. The files of these helpers are in `/System/`, and `launchd` starts them, so their parent is process 1. Neither the path nor the parents name the app.

## Proposed Solution

macOS records for each process which process it works for. Ask it for every program that would count to "System", and look from the answer in the same way as from the program itself. When an app or a session of Claude Code is found there, the program counts to it. This supplies the missing fact itself, so the root cause is gone and not only hidden.

The function that answers, `responsibility_get_pid_responsible_for_pid`, is not documented. It is looked up while the app runs. Without it, or without an answer, a program counts to "System" as before.

## Non-Goals

- What programs of other users have used. macOS does not tell it, and the difference still counts to "System".
- A command of the user that no app started, such as a tool in `/opt`. It keeps its own name and does not count to the terminal it came from.
- Which programs can be paused or ended. `MemoryGuard` has conditions of its own.

## Success Criteria

- Each example in the `usage-groups` spec has a test in `Tests/ResourceMonitorCoreTests/CoreTests.swift`, and `swift test` passes.
- `MacResourceMonitor --print` on a Mac with an open browser lists the memory of its pages under the browser.

## Impact

- Affected specs: usage-groups
- Affected code:
  - Modified: Sources/ResourceMonitorCore/Groups.swift, Sources/ResourceMonitorCore/Machine.swift, Sources/MacResourceMonitor/Sampler.swift, Sources/MacResourceMonitor/App.swift, Tests/ResourceMonitorCoreTests/CoreTests.swift, docs/design.md, CHANGELOG.md, Resources/Info.plist
