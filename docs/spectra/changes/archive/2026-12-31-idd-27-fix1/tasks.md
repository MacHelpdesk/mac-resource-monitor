## 1. The build script

- [x] 1.1 The app is built with the Swift of Xcode: `SWIFT_EXEC` and `SWIFT_EXEC_MANIFEST` are not used either. Verification: the test for "a Swift in the home folder", seen to fail before the script changes
- [x] 1.2 A bundle with a home path is not signed: the test covers the program and another file, and runs a copy of the script in a folder of its own. Verification: the test for "a home path in one file" fails with the check narrowed to the program, and with the check removed
