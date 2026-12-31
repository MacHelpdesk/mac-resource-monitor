## Problem

`--print` starts with the state of "open at login". For a person who never turned it on, the line is "登入時啟動：系統找不到這個 App". It reads like a fault of the app, and there is none.

## Root Cause

The words follow the documentation of `SMAppService.Status.notFound`: an error, the service was not found. macOS also gives this answer for an app that was never registered. Measured on macOS 27.4 with an app that only read its status, and said by Apple in its developer forum (thread 719862). `notRegistered` comes only after a registration was taken back.

## Proposed Solution

Name what both cases have in common: the app does not open at login, and the login items do not hold it. The line becomes "關（登入項目裡沒有這個 App）". It differs from the plain "關", so the answer of macOS stays visible. The words move to the tested part of the program, one test for each answer.

## Non-Goals

- Telling "never registered" from "macOS cannot find the app". The status does not carry the difference, and to find out, the app would have to register itself.
- Any change of the switch in the settings window. It asks only whether the app is on, and it already shows the reason when macOS refuses to turn it on.
- A release.

## Success Criteria

- `swift test` passes, with a test for each answer in the example.
- `MacResourceMonitor --print` still has the state in its first line.

## Impact

- Affected specs: login-item
- Affected code:
  - New: Sources/ResourceMonitorCore/LoginItem.swift, Tests/ResourceMonitorCoreTests/LoginItemTests.swift
  - Modified: Sources/MacResourceMonitor/App.swift, CHANGELOG.md, Resources/Info.plist
