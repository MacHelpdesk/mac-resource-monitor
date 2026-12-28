## MODIFIED Requirements

### Requirement: Without an app to name, a program of macOS counts to the system

A program that comes with macOS, or whose use cannot be read, and that has no app and no session in its own path or above it, SHALL count to the group "系統" when macOS does not name the program it works for, or when no app and no session is found from there.

#### Scenario: neither an app nor a session is found

- **WHEN** the answer is missing, is the program itself, is a program that is not in the list, or is a program that has neither an app nor a session in its own path or above it
- **THEN** the program counts to "系統"

##### Example: four answers that lead to neither

| Answer for a program in `/usr/libexec/` with the parent 1 | Origin |
| --- | --- |
| none | 系統 |
| the program itself | 系統 |
| a program that has ended | 系統 |
| another program in `/usr/libexec/` with the parent 1 | 系統 |

#### Scenario: macOS is asked about a process that is not there

- **WHEN** the number belongs to no process
- **THEN** the answer is missing, and no wrong number is handed on

##### Example: a number that no process has

- **GIVEN** the number 99999999
- **WHEN** macOS is asked for whom it works
- **THEN** there is no answer
