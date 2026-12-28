# usage-groups Specification

## Purpose

The list, the order, the record of each minute and the question about memory all name where a program comes from. This capability defines to which group a program counts, so that a person sees the app that uses the Mac and not only the parts it is made of.

## Requirements

### Requirement: A helper of macOS counts to the app it works for

A program that comes with macOS, or whose use cannot be read, and that has no app and no session of Claude Code in its own path or above it, SHALL count to the app or the session that is found in the path of the program it works for, or above that one.

#### Scenario: launchd started the helper

- **WHEN** the helper has no parent but `launchd`, and macOS names the program it works for
- **THEN** the helper counts to the app of that program

##### Example: a page of a browser

- **GIVEN** a browser with the path `/Applications/Browser.app/Contents/MacOS/Browser` that holds 1 GB, and a program in `/System/Library/Frameworks/WebKit.framework/` with the parent 1 that holds 3 GB and works for the browser
- **WHEN** the groups are made
- **THEN** the group "Browser" has 2 programs and 4 GB, and the group "系統" has 0 programs and 0 GB

#### Scenario: the helper works for a part of an app or of a session

- **WHEN** the program that the helper works for has no app in its own path, but one is above it
- **THEN** the helper counts to the app or the session above that program

##### Example: a tool below a session of Claude Code

- **GIVEN** a session of Claude Code in the folder `/work/alpha`, a shell `/bin/zsh` below it, and a program in `/usr/libexec/` with the parent 1 that works for the shell
- **WHEN** the origin of that program is asked for
- **THEN** it is the session "alpha"

#### Scenario: the use of the program cannot be read

- **WHEN** a program of another user has no app in its path or above it
- **THEN** it counts to the app it works for, and without one to "系統", wherever its file is

##### Example: a service of another user

| `/opt/service` with the parent 1, its use not readable, works for | Origin |
| --- | --- |
| the app "Big" | Big |
| nobody | 系統 |

---
### Requirement: Without an app to name, a program of macOS counts to the system

A program that comes with macOS, or whose use cannot be read, SHALL count to the group "系統" when macOS does not name the program it works for, or when no app and no session is found from there.

#### Scenario: no app is found

- **WHEN** the answer is missing, is the program itself, is a program that is not in the list, or is a program without an app
- **THEN** the program counts to "系統"

##### Example: four answers that name no app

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

---
### Requirement: What the program itself shows comes first

The app or the session in the path of a program or above it SHALL win over the program it works for. A program that does not come with macOS and has neither SHALL keep its own name.

#### Scenario: the answer names another app

- **WHEN** a program has an app above it, or is a command of the user, and macOS names another app
- **THEN** the answer is not used

##### Example: two programs that work for a terminal

| Program | Works for | Origin |
| --- | --- | --- |
| in `/usr/libexec/`, below the app "Big" | the app "Terminal" | Big |
| `/opt/tool` with the parent 1 | the app "Terminal" | tool |
