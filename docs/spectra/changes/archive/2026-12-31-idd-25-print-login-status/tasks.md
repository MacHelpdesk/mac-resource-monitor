## 1. The words

- [x] 1.1 The state of open at login names what is known: each of the five answers of macOS has the words of the example, and an unknown answer is not shown as off. Verification: the test for "each answer of macOS" in Tests/ResourceMonitorCoreTests/LoginItemTests.swift, seen to fail with the old words first
- [x] 1.2 [after: 1.1] The first line of `--print` uses these words and has no list of its own. Verification: run the debug build with `--print` and read the first line

## 2. The version

- [x] 2.1 [after: 1.2] CHANGELOG.md names the change, and Resources/Info.plist carries 0.2.8 (11), without a release. Verification: `scripts/check-version-bump.sh origin/main` passes after the commit
