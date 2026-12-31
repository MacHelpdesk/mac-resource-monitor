## Problem

The review of the first version found that `SWIFT_EXEC` can still choose another compiler, that the specification names more than the check looks for, and that no test covers a file other than the program.

## Root Cause

Only `PATH` and `TOOLCHAINS` were considered. Measured on macOS 27.4: with `SWIFT_EXEC` set to a `swiftc` in the home folder, `xcrun swift build` writes the search path of that toolchain into the program.

## Proposed Solution

Remove `SWIFT_EXEC` and `SWIFT_EXEC_MANIFEST` as well. Say in the specification what the check does: it looks for paths below `/Users`. Test a path in the program and in another file.

## Non-Goals

- Any change of the check for home paths. A home folder outside `/Users` was not covered before, and is not covered now.

## Success Criteria

- `swift test` passes, with a test for each example.
- The test fails when the check looks at the program only, and when the check is removed.

## Impact

- Affected specs: app-bundle
- Affected code:
  - Modified: scripts/build-app.sh, Tests/ResourceMonitorCoreTests/BuildScriptTests.swift
