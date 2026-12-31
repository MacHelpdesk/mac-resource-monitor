## MODIFIED Requirements

### Requirement: The app is built with the Swift of Xcode

The script SHALL build the app with the Swift of the selected Xcode. Another `swift` that comes first in `PATH`, a toolchain that `TOOLCHAINS` names, and a compiler that `SWIFT_EXEC` or `SWIFT_EXEC_MANIFEST` names SHALL NOT be used.

#### Scenario: the app is built where another Swift comes first

- **WHEN** the script runs where the environment prefers another Swift
- **THEN** the build uses the Swift of Xcode

##### Example: a Swift in the home folder

- **GIVEN** a `swift` that is not the one of Xcode comes first in `PATH`, and `TOOLCHAINS`, `SWIFT_EXEC` and `SWIFT_EXEC_MANIFEST` name another one
- **WHEN** the script runs
- **THEN** the build is called as `xcrun swift build` without these three variables, and the first `swift` is not called

### Requirement: A bundle with a home path is not signed

The script SHALL look for paths below `/Users` in every file of the bundle before it signs the app. When it finds one, it SHALL stop with an error, and SHALL NOT sign the app.

#### Scenario: the bundle is checked before it is signed

- **WHEN** a file of the bundle holds a path below `/Users`
- **THEN** the script stops and the app is not signed

##### Example: a home path in one file

| File that holds a path below `/Users` | Result |
| --- | --- |
| the program | an error that says "封裝檔含本機路徑，停止簽章。", and nothing is signed |
| the compiled icons | an error that says "封裝檔含本機路徑，停止簽章。", and nothing is signed |
