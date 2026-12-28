## MODIFIED Requirements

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
