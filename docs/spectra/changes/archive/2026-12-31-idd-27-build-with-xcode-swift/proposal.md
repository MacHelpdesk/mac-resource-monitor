## Problem

`scripts/build-app.sh` stops with "封裝檔含本機路徑，停止簽章。" for a person who has a Swift in the home folder, for example one of swiftly.

## Root Cause

The script calls `swift` by its name, so the environment decides which one builds. A Swift in the home folder writes its own place into the program as a search path. The check of the bundle finds this path and stops, as it should. `strip` and `actool` already come from Xcode by way of `xcrun`; the build does not. `xcrun` alone is not enough, because it follows `TOOLCHAINS`.

## Proposed Solution

Build with `xcrun swift`, with `TOOLCHAINS` removed. The app is then built as the check on GitHub builds it, whatever else is installed.

## Non-Goals

- Any change of the check for home paths.
- Removing the search path from a program that another Swift built. The app would then depend on what each person has installed.
- `swift test` and `swift build` as the README gives them. They make nothing that is passed on.
- A release.

## Success Criteria

- `swift test` passes, with a test for each example.
- The script makes the app with the Swift of swiftly first in PATH and with the Swift of Xcode first in PATH, and neither bundle holds a home path.

## Impact

- Affected specs: app-bundle
- Affected code:
  - New: Tests/ResourceMonitorCoreTests/BuildScriptTests.swift
  - Modified: scripts/build-app.sh, CHANGELOG.md
