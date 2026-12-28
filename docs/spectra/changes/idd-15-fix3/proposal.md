## Problem

A program can end while the list is read, and another one can take its number. A helper that worked for the first would then count to the app of the second. The spec also left out the session in two scenarios, and did not say which programs come with macOS.

## Root Cause

The answer of macOS is only a number. Nothing compared the program that has the number in the list with the one that had it when the helper was started. The scenarios were corrected one by one, and not read together.

## Proposed Solution

Do not use the answer when the program with that number started later than the helper. A helper cannot work for a program that was not there when it started; on one Mac this held for all of 1,477 pairs.

Write the three requirements anew, with "an app or a session" everywhere and a list of the folders that count as macOS.

## Non-Goals

- The path, the use and the answer of one program come from calls that follow each other within some microseconds. That the number changes hands between them is not looked for.
- The commands in `/usr/bin/` and `/bin/` keep their own names, as before.

## Success Criteria

- `swift test` passes, with a test for each example.

## Impact

- Affected specs: usage-groups
- Affected code:
  - Modified: Sources/ResourceMonitorCore/Machine.swift, Sources/ResourceMonitorCore/Groups.swift, Tests/ResourceMonitorCoreTests/CoreTests.swift, docs/design.md
