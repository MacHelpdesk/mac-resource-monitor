# usage-groups Specification

## Purpose

The list, the order, the record of each minute and the question about memory all name where a program comes from. This capability defines to which group a program counts, so that a person sees the app that uses the Mac and not only the parts it is made of.

## Requirements

### Requirement: A helper of macOS counts to the app it works for

A program shows an app or a session of Claude Code when its own path, or the path of a program above it, names one. The nearest session comes before the outermost app.

A program comes with macOS when its file is in `/System/` but not in `/System/Applications/`, or in `/usr/libexec/`, `/usr/sbin/`, `/sbin/` or `/Library/Apple/`. The commands in `/usr/bin/` and `/bin/` are run by the user and are not meant.

The program that another one, its helper, works for is the one in the list with the number that macOS names, unless that one started later than the helper: then it has only taken the number over, and the helper works for nobody. When the start of one of the two cannot be read, the answer of macOS is used.

A program that shows neither an app nor a session, and that comes with macOS or whose use cannot be read, SHALL count to the app or the session that the program it works for shows.

The number that macOS names for a program SHALL be read in the same pass as its path and its use. macOS SHALL NOT be asked again when the groups are made.

#### Scenario: the list is read

- **WHEN** the list of programs is read
- **THEN** each program in it carries the number that macOS names for it, or nothing when macOS does not say

##### Example: an answer and no answer

| macOS names for a program | The program is in the list and carries |
| --- | --- |
| the number 7 | the number 7 |
| nothing | nothing |

#### Scenario: launchd started the helper

- **WHEN** a helper of macOS shows neither an app nor a session, and the program it works for shows an app or a session
- **THEN** the helper counts to that app or session

##### Example: a page of a browser

- **GIVEN** a browser with the path `/Applications/Browser.app/Contents/MacOS/Browser` that holds 1 GB, and a program in `/System/Library/Frameworks/WebKit.framework/` with the parent 1 that holds 3 GB and works for the browser
- **WHEN** the groups are made
- **THEN** the group "Browser" has 2 programs and 4 GB, and the group "系統" has 0 programs and 0 GB

#### Scenario: the helper works for a part of an app or of a session

- **WHEN** the path of the program that the helper works for names neither an app nor a session, but the path of a program above it does
- **THEN** the helper counts to that app or session

##### Example: two tools with somebody above them

| A program in `/usr/libexec/` with the parent 1 works for | Origin |
| --- | --- |
| the shell `/bin/zsh` below a session of Claude Code in the folder `/work/alpha` | the session "alpha" |
| the shell `/bin/zsh` below the app "Big" | the app "Big" |

#### Scenario: the use of the program cannot be read

- **WHEN** the use of a program cannot be read, and it shows neither an app nor a session
- **THEN** it counts to the app or the session that the program it works for shows, and to "系統" when there is none, wherever its file is

##### Example: a service of another user

| `/opt/service` with the parent 1, its use not readable, works for | Origin |
| --- | --- |
| the app "Big" | the app "Big" |
| a session of Claude Code in the folder `/work/alpha` | the session "alpha" |
| nobody | 系統 |

#### Scenario: the number belongs to a later program

- **WHEN** the program that has the number in the list started later than the helper
- **THEN** the helper works for nobody

##### Example: an app that started before or after the helper

| Start of the helper | Start of the app "Big", which has the number that macOS names | Origin |
| --- | --- | --- |
| 200 | 100 | the app "Big" |
| 200 | 200 | the app "Big" |
| 200 | 300 | 系統 |
| cannot be read | 300 | the app "Big" |
| 200 | cannot be read | the app "Big" |

---
### Requirement: Without an app to name, a program of macOS counts to the system

A program that shows neither an app nor a session, and that comes with macOS or whose use cannot be read, SHALL count to the group "系統" when it works for nobody, or when the program it works for shows neither an app nor a session.

#### Scenario: neither an app nor a session is found

- **WHEN** the answer is missing, is the program itself, is a program that is not in the list, or is a program that shows neither an app nor a session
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

---
### Requirement: What the program itself shows comes first

The app or the session that a program shows SHALL win over the program it works for. A program that shows neither, that does not come with macOS and whose use can be read, SHALL keep its own name, and the program it works for is not used.

#### Scenario: the answer names another app

- **WHEN** macOS names another app for a program that shows an app or a session, or for a command of the user whose use can be read
- **THEN** the answer is not used

##### Example: three programs that work for a terminal

| Program | Works for | Origin |
| --- | --- | --- |
| in `/usr/libexec/`, below the app "Big" | the app "Terminal" | the app "Big" |
| `/opt/tool` with the parent 1 | the app "Terminal" | its own name "tool" |
| `/usr/bin/ssh` with the parent 1 | the app "Terminal" | its own name "ssh" |

---
### Requirement: The terminal shows memory users

The terminal SHALL list every group using at least 0.05 CPU cores, 1% of the GPU or 0.5% of total RAM. It SHALL always include Claude Code and its sessions.

#### Scenario: a quiet app holds memory

- **WHEN** eight programs are busy and an idle browser holds exactly 0.5% of RAM
- **THEN** the browser is also printed, even when the window has room for only eight groups

---
### Requirement: Other has a breakdown

The window SHALL keep the full count and totals of groups outside the main list or session list. Each Other row SHALL independently disclose its own members in pages of ten, using the current order and unthresholded shares. While members are unlisted, a control below them SHALL tell their count and their total in the current order (RAM in the mixed order) and SHALL list ten more. Closing the row SHALL start again at ten.

#### Scenario: expanding other

- **WHEN** 357 groups fall below the thresholds and the user expands Other in RAM order
- **THEN** the ten largest RAM users in that set appear first and 347 remain unlisted
- **AND** listing more shows the next ten below the same ten, until none is unlisted
- **AND** changing the order or receiving a sample recomputes the breakdown without adding any of those groups to the total a second time

---
### Requirement: A parent must not be younger than its child

Every upward and downward walk SHALL ignore an edge if both start times are known and the parent started later. Equal or missing times SHALL preserve the edge. CPU counters SHALL start anew when a process number changes owners between readings.

#### Scenario: an intermediate parent has a reused number

- **WHEN** a tool started at tick 400, its shell at 200 and the app now holding the shell's parent number at 300
- **THEN** neither the tool nor a helper working for the shell counts to that app

#### Scenario: protection cannot cross a reused number

- **WHEN** workers precede their apparent parent
- **THEN** they do not form a job under it or inherit its exemption
- **AND** they contribute no work to that parent's leftover or resident totals

---
### Requirement: GPU deltas must refer to one process

When two known start times for the same PID differ, the group SHALL discard only that PID's GPU delta for that interval. Equal or unknown start times SHALL preserve the existing calculation.

#### Scenario: GPU counters change owners

- **WHEN** two processes in one group appear to use 25% and 50% of the GPU, and only the first PID has changed owners
- **THEN** the group shows 50% for this interval
- **AND** the new owner contributes again at the next comparable reading
