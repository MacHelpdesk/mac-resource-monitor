## Problem

One scenario says that a helper counts to "System" when it works for a program without an app. Another scenario of the same spec says that such a helper counts to the session of Claude Code above that program. A shell below a session fits both.

## Root Cause

The scenario was written with apps in mind and left out the session, which the text of its requirement names.

## Proposed Solution

Say in the scenario that neither an app nor a session is found. The program already works this way.

## Non-Goals

- Any change of how programs are grouped.

## Success Criteria

- `swift test` passes, with a test for each example.

## Impact

- Affected specs: usage-groups
- Affected code:
  - Modified: Sources/ResourceMonitorCore/Machine.swift, Sources/ResourceMonitorCore/Groups.swift, Tests/ResourceMonitorCoreTests/CoreTests.swift, docs/design.md, docs/spectra/config.yaml
