# app-bundle Specification

## Purpose

`scripts/build-app.sh` makes the app that people install. This capability defines which Swift builds it, and what is checked before it is signed.

## Requirements

### Requirement: The app is built with the Swift of Xcode

The script SHALL build the app with the Swift of the selected Xcode. Another `swift` that comes first in `PATH`, and a toolchain that `TOOLCHAINS` names, SHALL NOT be used.

#### Scenario: the app is built where another Swift comes first

- **WHEN** the script runs where the environment prefers another Swift
- **THEN** the build uses the Swift of Xcode

##### Example: a Swift in the home folder

- **GIVEN** a `swift` that is not the one of Xcode comes first in `PATH`, and `TOOLCHAINS` names a toolchain
- **WHEN** the script runs
- **THEN** the build is called as `xcrun swift build` without `TOOLCHAINS`, and the first `swift` is not called


<!-- @trace
source: idd-27-build-with-xcode-swift
updated: 2026-12-31
code:
  - CHANGELOG.md
  - Tests/ResourceMonitorCoreTests/BuildScriptTests.swift
  - scripts/build-app.sh
-->

---
### Requirement: A bundle with a home path is not signed

The script SHALL look for paths of a home folder in every file of the bundle before it signs the app. When it finds one, it SHALL stop with an error, and SHALL NOT sign the app.

#### Scenario: the bundle is checked before it is signed

- **WHEN** a file of the bundle holds the path of a home folder
- **THEN** the script stops and the app is not signed

##### Example: a program with a home path

- **GIVEN** the build left a program that holds a path below `/Users`
- **WHEN** the script runs
- **THEN** it ends with an error and says "封裝檔含本機路徑，停止簽章。", and nothing is signed

<!-- @trace
source: idd-27-build-with-xcode-swift
updated: 2026-12-31
code:
  - CHANGELOG.md
  - Tests/ResourceMonitorCoreTests/BuildScriptTests.swift
  - scripts/build-app.sh
-->