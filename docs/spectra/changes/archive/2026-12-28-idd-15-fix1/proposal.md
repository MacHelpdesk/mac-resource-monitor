## Problem

The first version asked macOS for whom a program works after the list of programs had been read. A program that ended in between, and whose number went to another one, would have counted to the app of the later program. The spec also gave two rules for a program that does not come with macOS and whose use cannot be read.

## Root Cause

The answer and the rest of what is known of a program came from two readings that only shared the number of the process, and numbers are used again. The third requirement did not say that it is about programs whose use can be read.

## Proposed Solution

Read the answer with the path and the use, and keep it in the list. The groups then come from one reading. The functions that make the groups need no parameter for it.

State the order of the three rules: what the program itself shows, then the program it works for, then "System" or its own name.

## Non-Goals

- A Mac on which macOS does not have the function. There nobody is named, and the groups are as they were.

## Success Criteria

- `swift test` passes, with a test for each example.

## Impact

- Affected specs: usage-groups
- Affected code:
  - Modified: Sources/ResourceMonitorCore/Machine.swift, Sources/ResourceMonitorCore/Groups.swift, Tests/ResourceMonitorCoreTests/CoreTests.swift, docs/design.md
