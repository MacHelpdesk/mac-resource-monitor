## Problem

The spec says that a program that started later is not the one a helper works for, but not what happens when one of the two starts cannot be read.

## Root Cause

The start is read together with the use, and the use of a program of another user cannot be read.

## Proposed Solution

Say that the answer is used then. A helper whose start cannot be read adds no processor time and no memory to a group, because these cannot be read either. When only the start of the app cannot be read, the app belongs to another user, which is rare. Define "the program it works for" once, with this rule in it, and let every scenario use the term.

## Non-Goals

- Another source for the start of a program.
- The programs above another one are found by the number of the parent, as before this change.

## Success Criteria

- `swift test` passes, with a test for each example.

## Impact

- Affected specs: usage-groups
- Affected code:
  - Modified: Sources/ResourceMonitorCore/Machine.swift, Tests/ResourceMonitorCoreTests/CoreTests.swift, docs/design.md
