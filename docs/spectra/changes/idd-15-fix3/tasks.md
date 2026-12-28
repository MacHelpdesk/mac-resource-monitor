## 1. A number that is used again

- [x] 1.1 A helper of macOS counts to the app it works for, but not to one that started later. Verification: the test for "an app that started before or after the helper" fails without the comparison
- [x] 1.2 The test for "an answer and no answer" gives the answers itself. Verification: `swift test`

## 2. The spec as a whole

- [x] 2.1 Without an app to name, a program of macOS counts to the system: each scenario names the app and the session. Verification: the tests for "a service of another user" and "four answers that lead to neither"
- [x] 2.2 What the program itself shows comes first, and the commands in `/usr/bin/` keep their names. Verification: the test for "three programs that work for a terminal"
- [x] 2.3 `docs/design.md` says why a later program is not used. Verification: content review
