import Foundation
import Testing

/// Runs a copy of `scripts/build-app.sh` with stand-ins for its tools: nothing is compiled, signed or replaced.
@Suite struct BuildScriptTests {
    // spectra-scenario: app-bundle / the app is built where another Swift comes first / a Swift in the home folder
    @Test func `The app is built with the Swift of Xcode`() throws {
        let run = try Run(built: false)
        #expect(run.calls == ["xcrun swift build --configuration release, chosen: "])
    }

    // spectra-scenario: app-bundle / the bundle is checked before it is signed / a home path in one file
    @Test(arguments: ["PROGRAM", "ICONS"])
    func `A bundle with a home path is not signed`(file: String) throws {
        let run = try Run(built: true, leaving: [file: "/Users" + "/someone/Library/Developer"])
        #expect(run.status != 0)
        #expect(run.output.contains("封裝檔含本機路徑，停止簽章。"))
        #expect(run.calls.contains { $0.hasPrefix("xcrun strip") })
        #expect(!run.calls.contains { $0.contains("--sign") })
    }

    private struct Run {
        let status: Int32, output: String, calls: [String]

        /// - Parameters:
        ///   - built: whether the build succeeds.
        ///   - leaving: what the tools write into the program and into the compiled icons.
        init(built: Bool, leaving: [String: String] = [:]) throws {
            let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            let files = FileManager.default, folder = files.temporaryDirectory.appending(path: "build-app-\(UUID().uuidString)")
            let tools = folder.appending(path: "tools"), log = folder.appending(path: "calls")
            for name in ["tools", ".build", "scripts", "Resources"] { try files.createDirectory(at: folder.appending(path: name), withIntermediateDirectories: true) }
            defer { try? files.removeItem(at: folder) }
            for name in ["scripts/build-app.sh", "Resources/Info.plist"] { try files.copyItem(at: root.appending(path: name), to: folder.appending(path: name)) }
            let stands = [
                "swift": "exit 1",
                "codesign": "exit 1",
                "xcrun": """
                case "$*" in
                *--show-bin-path) echo "$FOLDER" ;;
                "swift build "*) \(built) && echo "${PROGRAM-}" > "$FOLDER/MacResourceMonitor" ;;
                "actool "*)
                    until [ $# -lt 2 ]; do
                        if [ "$1" = --compile ]; then echo "${ICONS-}" > "$2/Assets.car"; fi
                        if [ "$1" = --output-partial-info-plist ]; then plutil -create xml1 "$2"; fi
                        shift
                    done ;;
                esac
                """,
            ]
            for (name, body) in stands {
                let tool = tools.appending(path: name)
                try "#!/bin/bash\necho \"\(name) $*, chosen: ${TOOLCHAINS-}${SWIFT_EXEC-}${SWIFT_EXEC_MANIFEST-}\" >> \"$FOLDER/calls\"\n\(body)\n".write(to: tool, atomically: true, encoding: .utf8)
                try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
            }
            let script = Process(), pipe = Pipe()
            script.executableURL = URL(filePath: "/bin/bash")
            script.arguments = [folder.appending(path: "scripts/build-app.sh").path]
            script.environment = leaving.merging([
                "PATH": "\(tools.path):/usr/bin:/bin", "FOLDER": folder.path,
                "TOOLCHAINS": "org.swift.another", "SWIFT_EXEC": "/another/swiftc", "SWIFT_EXEC_MANIFEST": "/another/swiftc",
            ]) { $1 }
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
