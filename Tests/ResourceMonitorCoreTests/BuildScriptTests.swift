import Foundation
import Testing

/// Runs `scripts/build-app.sh` with stand-ins for its tools: nothing is compiled, signed or replaced.
@Suite struct BuildScriptTests {
    // spectra-scenario: app-bundle / the app is built where another Swift comes first / a Swift in the home folder
    @Test func `The app is built with the Swift of Xcode`() throws {
        let run = try Run(program: nil)
        #expect(run.calls == ["xcrun swift build --configuration release, TOOLCHAINS: none"])
    }

    // spectra-scenario: app-bundle / the bundle is checked before it is signed / a program with a home path
    @Test func `A program with a home path is not signed`() throws {
        let run = try Run(program: "\0/Users" + "/someone/Library/Developer\0")
        #expect(run.status != 0)
        #expect(run.output.contains("封裝檔含本機路徑，停止簽章。"))
        #expect(run.calls.contains { $0.hasPrefix("xcrun strip") })
        #expect(!run.calls.contains { $0.contains("--sign") })
    }

    private struct Run {
        let status: Int32, output: String, calls: [String]

        /// - Parameter program: what the build leaves behind, or nil for a build that fails.
        init(program: String?) throws {
            let files = FileManager.default, folder = files.temporaryDirectory.appending(path: "build-app-\(UUID().uuidString)")
            let tools = folder.appending(path: "tools"), log = folder.appending(path: "calls")
            try files.createDirectory(at: tools, withIntermediateDirectories: true)
            defer { try? files.removeItem(at: folder) }
            try program?.write(to: folder.appending(path: "MacResourceMonitor"), atomically: true, encoding: .utf8)
            let stands = [
                "swift": "exit 1",
                "codesign": "exit 1",
                "xcrun": """
                case "$*" in
                *--show-bin-path) echo "$FOLDER" ;;
                "swift build "*) [ -e "$FOLDER/MacResourceMonitor" ] ;;
                "actool "*) until [ $# -lt 2 ] || [ "$1" = --output-partial-info-plist ]; do shift; done; plutil -create xml1 "$2" ;;
                esac
                """,
            ]
            for (name, body) in stands {
                let tool = tools.appending(path: name)
                try "#!/bin/bash\necho \"\(name) $*, TOOLCHAINS: ${TOOLCHAINS-none}\" >> \"$FOLDER/calls\"\n\(body)\n".write(to: tool, atomically: true, encoding: .utf8)
                try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
            }
            let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let script = Process(), pipe = Pipe()
            script.executableURL = URL(filePath: "/bin/bash")
            script.arguments = [root.appending(path: "scripts/build-app.sh").path]
            script.environment = ["PATH": "\(tools.path):/usr/bin:/bin", "FOLDER": folder.path, "TOOLCHAINS": "org.swift.another"]
            script.standardOutput = pipe
            script.standardError = pipe
            try script.run()
            output = String(decoding: try pipe.fileHandleForReading.readToEnd() ?? Data(), as: UTF8.self)
            script.waitUntilExit()
            status = script.terminationStatus
            calls = try String(contentsOf: log, encoding: .utf8).split(separator: "\n").map(String.init)
        }
    }
}
