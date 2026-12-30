# Resident programs

## Purpose

Distinguish probable duplicate servers in Claude Code from long-running hooks without displaying or persisting arguments.

## Requirements

### Requirement: Duplicate detection needs evidence of a shared launch

The monitor SHALL ignore executable and recognized script paths with a `hooks` directory, including launchers. A duplicate SHALL have another direct child of the same session with the same resolved executable and arguments, both at least 600 seconds old, whose ages differ by at most 30 seconds. The timing heuristic SHALL NOT be used to reject a matching orphan.

#### Scenario: one waiting process per command

- **WHEN** three identical commands have been running for 700, 1,200 and 8,000 seconds
- **THEN** none count as duplicates

#### Scenario: mixed launch times

- **WHEN** three identical copies start within eight seconds in a session, alongside two isolated launches
- **THEN** count only the three close launches, with each one's CPU and RAM counted once
- **AND** if any listed root disappears, changes parent or has a new start time, rescan before displaying its usage
