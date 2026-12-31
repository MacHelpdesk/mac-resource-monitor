## 1. The build

- [x] 1.1 The app is built with the Swift of Xcode: another `swift` in PATH and a toolchain in TOOLCHAINS are not used. Verification: the test for "a Swift in the home folder" in Tests/ResourceMonitorCoreTests/BuildScriptTests.swift, seen to fail with the old script first
- [x] 1.2 A bundle with a home path is not signed: the check stays as it is. Verification: the test for "a program with a home path" in the same file, and no change to the check in the diff
- [x] 1.3 [after: 1.1] The script makes the app with each Swift first in PATH, and neither bundle holds a home path. Verification: run it both ways and search every file of the bundle

## 2. The notes

- [x] 2.1 [after: 1.1] CHANGELOG.md names the change. Verification: read the entry under Unreleased
