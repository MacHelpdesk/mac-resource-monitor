## 1. Origin of a program

- [x] 1.1 A helper of macOS counts to the app it works for: a page of a browser adds its memory to the browser. Verification: the test for "a page of a browser" fails before the change and passes after it
- [x] 1.2 A helper of macOS counts to the app it works for, also when the app or the session is above the program it works for. Verification: the test for "a tool below a session of Claude Code" fails before the change and passes after it
- [x] 1.3 A helper of macOS counts to the app it works for, and so does a program whose use cannot be read. Verification: the test for "a service of another user"
- [x] 1.4 Without an app to name, a program of macOS counts to the system. Verification: the test for "four answers that name no app"
- [x] 1.5 What the program itself shows comes first: a program below an app stays with it, and a command of the user keeps its name. Verification: the test for "two programs that work for a terminal"

## 2. The answer of macOS

- [x] 2.1 `Machine.responsible` hands out the program that macOS names, and nothing for a number that no process has. Verification: the test for "a number that no process has"
- [x] 2.2 The list, the record of each minute, the question about memory and `--print` all use the answer. Verification: the parameter has no default, so the build fails when one of them leaves it out; `MacResourceMonitor --print` lists the pages of an open browser under the browser

## 3. Documents

- [x] 3.1 `docs/design.md`, `CHANGELOG.md` and the version in `Resources/Info.plist` say what changed. Verification: content review and `scripts/check-version-bump.sh origin/main`
