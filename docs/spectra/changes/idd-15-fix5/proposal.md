## Problem

The spec says that a helper whose start cannot be read adds only itself to the number of programs. The use of the GPU is read elsewhere, and moves with the helper.

## Root Cause

The sentence was an explanation and no rule, and was not compared with the use of the GPU.

## Proposed Solution

Take the sentence out. Say that the list carries the number that macOS names, and that the groups decide whether it is used.

## Non-Goals

- Any change of how programs are grouped.

## Success Criteria

- `swift test` passes, with a test for each example.

## Impact

- Affected specs: usage-groups
- Affected code:
  - Modified: Tests/ResourceMonitorCoreTests/CoreTests.swift, docs/design.md
