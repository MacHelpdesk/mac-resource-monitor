# login-item Specification

## Purpose

The first line of `--print` says whether the app opens at login. This capability defines the words for each answer of macOS, so that a person who never turned it on does not read a fault.

## Requirements

### Requirement: The state of open at login names what is known

The first line of `--print` SHALL give the state of "open at login" in the words of the example below.

macOS answers "not found" for an app that was never registered as well as for an app that it cannot find. The words for this answer SHALL be true in both cases: they SHALL say that the app does not open at login, and SHALL NOT say that macOS cannot find the app. They SHALL differ from the words for "not registered".

An answer that this version does not know SHALL be shown as unknown, and SHALL NOT be shown as off.

#### Scenario: the state is printed

- **WHEN** macOS gives an answer about the login item of the app
- **THEN** the line shows the words for this answer

##### Example: each answer of macOS

| Answer of macOS | Words |
| --- | --- |
| enabled | 開 |
| not registered | 關 |
| requires approval | 在系統設定裡被關掉 |
| not found | 關（登入項目裡沒有這個 App） |
| an answer that this version does not know | 不明 |

<!-- @trace
source: idd-25-print-login-status
updated: 2026-12-31
code:
  - CHANGELOG.md
  - Resources/Info.plist
  - Sources/MacResourceMonitor/App.swift
  - Sources/ResourceMonitorCore/LoginItem.swift
  - Tests/ResourceMonitorCoreTests/LoginItemTests.swift
-->