import Foundation
@testable import ResourceMonitorCore
import Testing

private let claude = "/opt/share/claude/versions/2.1.0"
private let gigabyte = 1_073_741_824.0

@Suite struct GroupTests {
    @Test func `Programs of one session count to its folder, others to their app or the system`() {
        func list(_ used: Double) -> [Program] {
            [Program(id: 10, parent: 1, path: claude, used: used), Program(id: 11, parent: 10, path: "/bin/zsh", used: 0),
             Program(id: 12, parent: 11, path: "/usr/bin/swift-frontend", used: used * 2), Program(id: 20, parent: 1, path: claude, used: 0),
             Program(id: 30, parent: 1, path: "/Applications/Big.app/Contents/MacOS/Big", used: used),
             Program(id: 31, parent: 30, path: "/Applications/Big.app/Contents/Helper.app/Contents/MacOS/Helper", used: used),
             Program(id: 40, parent: 1, path: "/usr/sbin/rootd"), Program(id: 50, parent: 1, path: "/opt/tool", used: used)]
        }
        let all = usages(list(0), list(10), seconds: 10, busy: 8) { $0 == 10 ? "/work/alpha" : "/work/beta" }
        #expect(all.map(\.name) == ["Claude Code", "Big", "系統", "tool"])
        #expect(all.map(\.cores) == [3, 2, 2, 1])
        #expect(all[0].parts.map(\.name) == ["alpha", "beta"])
        #expect(all[0].parts.map(\.programs) == [3, 1])
    }

    @Test func `Two folders with one name are two`() {
        let programs = [Program(id: 10, parent: 1, path: claude, used: 0), Program(id: 20, parent: 1, path: claude, used: 0), Program(id: 30, parent: 1, path: claude, used: 0)]
        let parts = usages(programs, programs, seconds: 1, busy: 0) { $0 == 10 ? "/work/client/api" : "/work/internal/api" }[0].parts
        #expect(Set(parts.map(\.name)) == ["client/api", "internal/api"])
        #expect(parts.map(\.programs).sorted() == [1, 2])
    }

    @Test func `A session below another one is a session of its own`() {
        let programs = [Program(id: 10, parent: 1, path: claude), Program(id: 11, parent: 10, path: claude), Program(id: 12, parent: 11, path: "/bin/ls")]
        let origins = Origins(programs) { "/work/\($0)" }
        #expect(origins.origin(programs[2]) == .init(kind: .session, name: "11", place: "/work/11"))
    }
}

@Suite struct LeftoverTests {
    private let base = Program(id: 100, parent: 1, path: "/Applications/Xcode.app/Contents/Developer/usr/bin/xctest", used: 14_000, age: 21_000, started: 5, group: 100, session: 1)

    @Test func `A test that nobody waits for is named`() {
        #expect(leftovers([base], jobs: [1]) == [Leftover(id: 100, started: 5, name: "xctest", age: 21_000, used: 14_000)])
    }

    @Test func `What is there on purpose is not named`() {
        func none(_ change: (inout Program) -> Void, jobs: Set<Int32> = [], others: [Program] = []) -> Bool {
            var program = base
            change(&program)
            return leftovers([program] + others, jobs: jobs).isEmpty
        }
        #expect(none({ $0.parent = 7 }))
        #expect(none({ _ in }, jobs: [100]))
        #expect(none({ $0.session = 100 }))
        #expect(none({ $0.path = "/usr/libexec/thing" }))
        #expect(none({ $0.path = claude }))
        #expect(none({ $0.age = 599 }))
        #expect(none({ $0.used = 59 }))
        #expect(none({ $0.used = 900 }))
        #expect(none({ $0.used = nil }))
        // A command in a pipe, whose shell is still there.
        #expect(none({ $0.group = 90 }, others: [Program(id: 90, parent: 7, path: "/bin/zsh", group: 90)]))
        #expect(!none({ $0.group = 90 }))
    }

    @Test func `The work of the programs below counts`() {
        var shell = base
        (shell.path, shell.used) = ("/bin/bash", 0)
        let below = Program(id: 101, parent: 100, path: "/usr/bin/yes", used: 9_000, age: 20_000, group: 100)
        #expect(leftovers([shell, below], jobs: []).map(\.used) == [9_000])
    }
}

@Suite struct ResidentTests {
    /// 27 December 2026: its file was deleted while old sessions still had it running, twice each.
    @Test func `A server that runs twice is named, also when its file is gone`() {
        let session = Program(id: 10, parent: 1, path: claude, used: 0, age: 9_000)
        let servers = [11, 12].map { Program(id: $0, parent: 10, path: "", used: 0, memory: 5, age: 8_000) }
        let found = Residents([session] + servers) { $0 == 10 ? ["claude"] : ["/opt/bin/CheServer", "--quiet"] }
        #expect(found.findings.map(\.name) == ["CheServer"])
        #expect(found.findings.map(\.kind) == [.twice(sessions: 1)])
        #expect(found.findings.map(\.memory) == [10])
        #expect(Residents([session, servers[0]]) { _ in ["/opt/bin/CheServer"] }.findings.isEmpty)
        // Two others whose files are gone too.
        #expect(Residents([session] + servers) { ["/opt/bin/Server\($0)"] }.findings.isEmpty)
    }
}

@Suite struct MemoryGuardTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0), total = 128 * gigabyte

    private func program(_ size: Double, id: Int32 = 100, path: String = "/opt/duckdb") -> Program {
        Program(id: id, parent: 1, path: path, used: 1, memory: size * gigabyte, started: UInt64(id))
    }
    /// The seconds until the first verdict, when a program takes so many gigabytes a second and `free` were left at first.
    private func run(rate: Double, upTo limit: Double = 1000, free: Double, held: Double = 0) -> (second: Int, left: Double, MemoryGuard.Verdict)? {
        var guardian = MemoryGuard()
        for second in 0..<120 {
            let size = min(Double(second) * rate, limit), left = free - size, now = start + Double(second)
            let memory = Memory(total: total, held: total - left * gigabyte)
            guard left > 0 else { return nil }
            if guardian.needsPrograms(memory, now: now), let first = guardian.judge([program(held + size)], memory, now: now).first { return (second, left, first) }
        }
        return nil
    }

    /// 24 December 2026: 81.7 GB in 36 seconds.
    @Test func `The query that stopped a whole Mac is caught while memory is left`() throws {
        let found = try #require(run(rate: 81.7 / 36, free: 60))
        guard case .runaway(let one) = found.2 else { Issue.record("not a runaway"); return }
        #expect(one.id == 100)
        #expect(found.left >= 10)
    }

    @Test func `A fast start of something large is left alone while much is left`() {
        #expect(run(rate: 5, upTo: 20, free: 60) == nil)
    }

    @Test func `What is small is never named, however fast`() {
        #expect(run(rate: 2, upTo: 12, free: 13.5) == nil)
    }

    @Test func `What only holds much is told once`() {
        var guardian = MemoryGuard()
        let memory = Memory(total: total, held: 110 * gigabyte)
        #expect(guardian.judge([program(34)], memory, now: start) == [.large(program(34))])
        #expect(guardian.judge([program(34)], memory, now: start + 10) == [])
        // After there was enough for a while, it is news again.
        #expect(guardian.judge([program(34)], Memory(total: total, held: 60 * gigabyte), now: start + 20) == [])
        #expect(guardian.judge([program(34)], memory, now: start + 30) == [.large(program(34))])
    }

    @Test func `What the user lets run on, and what is paused, is left alone`() {
        let memory = Memory(total: total, held: 120 * gigabyte)
        var guardian = MemoryGuard()
        _ = guardian.judge([program(20)], memory, now: start)
        #expect(guardian.judge([program(24)], memory, now: start + 1) == [.runaway(program(24))])
        var paused = program(28)
        paused.stopped = true
        #expect(guardian.judge([paused], memory, now: start + 2) == [])
        guardian.allow(100, started: 100)
        #expect(guardian.judge([program(32)], memory, now: start + 3) == [])
        // Another program with the same number.
        var other = program(36)
        (other.started, other.age) = (7, 1)
        #expect(guardian.judge([other], memory, now: start + 4) == [.runaway(other)])
    }

    /// Lists come a little more than two seconds apart, so growth must not fall between them.
    @Test func `A slower growth is found too`() {
        var guardian = MemoryGuard(), found: [MemoryGuard.Verdict] = []
        for step in 0..<10 where found.isEmpty {
            let time = Double(step) * 2.05
            found = guardian.judge([program(20 + time * 0.2)], Memory(total: total, held: 118 * gigabyte), now: start + time)
        }
        #expect(found.count == 1)
    }

    @Test func `A program that could not be read once has not grown`() {
        let memory = Memory(total: total, held: 120 * gigabyte)
        var guardian = MemoryGuard(), old = program(16)
        old.age = 5_000
        #expect(guardian.judge([old], memory, now: start) == [])
        #expect(guardian.judge([], memory, now: start + 2) == [])
        #expect(guardian.judge([old], memory, now: start + 4) == [])
        // One that was started since has.
        var new = program(16, id: 7)
        new.age = 1
        #expect(guardian.judge([new], memory, now: start + 6) == [.runaway(new)])
    }

    @Test func `The answer of the user holds although the program was small for a while`() {
        let memory = Memory(total: total, held: 120 * gigabyte)
        var guardian = MemoryGuard()
        guardian.allow(100, started: 100)
        for (second, size) in [20, 0.1, 14, 20].enumerated() { #expect(guardian.judge([program(size)], memory, now: start + Double(second)) == []) }
    }

    @Test func `A list of all programs is asked for only when there is a reason`() {
        var guardian = MemoryGuard()
        func ask(_ second: Double, free: Double) -> Bool {
            let memory = Memory(total: total, held: total - free * gigabyte), needs = guardian.needsPrograms(memory, now: start + second)
            if needs { _ = guardian.judge([], memory, now: start + second) }
            return needs
        }
        #expect(ask(0, free: 60))
        #expect((1..<10).allSatisfy { !ask(Double($0), free: 60) })
        #expect(ask(10, free: 60))
        #expect(ask(11, free: 58))
        #expect(!ask(12, free: 58))
        #expect(ask(13, free: 19) && !ask(14, free: 19) && ask(15, free: 19))
    }

    @Test func `What the Mac needs is not paused`() {
        func can(_ path: String) -> Bool { program(20, path: path).canBePaused }
        #expect(can("/opt/duckdb") && can("/Applications/Big.app/Contents/MacOS/Big") && can("/System/Applications/Preview.app/Contents/MacOS/Preview"))
        #expect(can("/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/com.apple.WebKit.WebContent"))
        #expect(!can("/System/Library/CoreServices/WiFiAgent.app/Contents/MacOS/WiFiAgent"))
        #expect(!can("/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder"))
        #expect(!can("/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer"))
        // The user can end a service that macOS starts anew, and nothing that belongs to another user.
        #expect(program(20, path: "/System/Library/CoreServices/WiFiAgent.app/Contents/MacOS/WiFiAgent").canBeEnded)
        #expect(!program(20, path: "/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder").canBeEnded)
        #expect(!Program(id: 5, parent: 1, path: "/opt/rootd", memory: 1).canBeEnded)
        #expect(!Program(id: getpid(), parent: 1, path: "/opt/x", used: 1).canBePaused)
    }
}

@Suite struct IconTests {
    /// At which looks it tells, and whether it is missing after the last one.
    private func looks(_ placed: [Bool?], told: Bool = false) -> (tells: [Int], isMissing: Bool) {
        var icon = IconPlace()
        let tells = placed.indices.filter { icon.see(placed: placed[$0], told: told) }
        return (tells, icon.isMissing)
    }
    private let few = [Bool?](repeating: false, count: IconPlace.enough - 1), many = [Bool?](repeating: false, count: 30)

    @Test func `An icon without a place is told once, and not at once`() {
        #expect(looks(few) == ([], false))
        #expect(looks(many) == ([IconPlace.enough - 1], true))
    }

    @Test func `What was told at an earlier start is only shown`() {
        #expect(looks(many, told: true) == ([], true))
    }

    @Test func `A place for a moment, as at the start, is not a place yet`() {
        var icon = IconPlace(), placed = [Bool]()
        for one in [true, false, true, true, nil] {
            _ = icon.see(placed: one, told: true)
            placed.append(icon.isPlaced)
        }
        #expect(placed == [false, false, false, true, false])
    }

    @Test func `An icon that comes back is not missing, and a locked screen says nothing`() {
        #expect(looks(many + [true]).isMissing == false)
        #expect(looks(few + [nil] + few) == ([], false))
        #expect(looks(many + [nil]).isMissing)
    }
}

@Suite struct HistoryTests {
    @Test func `Time without a record parts the minutes`() {
        let times = [0.0, 60, 125, 3600, 3660].map { Minute(time: Date(timeIntervalSince1970: $0), cores: 1, held: 0, usages: []) }
        #expect(stretches(times).map(\.count) == [3, 2])
        #expect(stretches([]).isEmpty)
        #expect(recorded(near: times[0].time.addingTimeInterval(80), in: times) == times[1])
        #expect(recorded(near: times[0].time.addingTimeInterval(1800), in: times) == nil)
    }

    private let folder = FileManager.default.temporaryDirectory.appending(path: "monitor-\(UUID().uuidString)")
    private func minute(_ time: Double) -> Minute {
        Minute(time: Date(timeIntervalSinceReferenceDate: time * 60), cores: 3, held: 5, usages: [
            Usage(kind: .claudeCode, name: "Claude Code", cores: 2, memory: 0, programs: 2, parts: [
                Usage(kind: .session, name: "alpha", cores: 1.5, memory: 0, programs: 1), Usage(kind: .session, name: "beta", cores: 0.01, memory: 0, programs: 1)]),
            Usage(kind: .app, name: "Big", cores: 1.7, memory: 0, programs: 1)])
    }

    @Test func `The last six hours are kept, only for the user, and survive a restart`() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "history.jsonl")
        var history = History(file, now: minute(0).time)
        for time in 0..<900 { try history.add(minute(Double(time))) }
        #expect(history.minutes.count == 361)
        #expect(history.minutes[0].top.map(\.name) == ["Big", "Claude Code（alpha）"])
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600)
        // A line that was cut off by a crash.
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"time\":12".utf8))
        try handle.close()
        let again = History(file, now: minute(899).time)
        #expect(again.minutes == history.minutes)
        #expect(try String(contentsOf: file, encoding: .utf8).split(separator: "\n").count <= 361 + 61)
        // The next minute is not written behind the rest of that line, and nobody else can read the file any more.
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        var third = again
        try third.add(minute(900))
        #expect(History(file, now: minute(900).time).minutes == third.minutes)
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600)
        #expect(History(file, now: minute(2000).time).minutes.isEmpty)
    }
}

/// With real programs of this Mac.
@Suite struct RealTests {
    /// A program that really takes a gigabyte and a half in about two seconds, judged as if this were a Mac of 8 GB.
    @Test func `A program that takes memory quickly is found and paused before it has it all`() async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/usr/bin/perl")
        process.arguments = ["-e", "my @a; for (1..60) { push @a, 'x' x 50_000_000; select(undef, undef, undef, 0.05) } sleep 20"]
        try process.run()
        defer { process.terminate(); kill(process.processIdentifier, SIGCONT) }
        var guardian = MemoryGuard(), found: Program?
        for _ in 0..<60 where found == nil {
            let programs = Machine.programs(), size = programs.first { $0.id == process.processIdentifier }?.memory ?? 0
            let memory = Memory(total: 8 * gigabyte, held: 6 * gigabyte + size)
            // The others of this Mac are left out: judged by 8 GB, large ones would be named.
            for verdict in guardian.judge(programs.filter { $0.id == process.processIdentifier }, memory, now: Date()) {
                guard case .runaway(let one) = verdict, one.canBePaused, Signals.pause(one.id, started: one.started) else { continue }
                found = one
            }
            try await Task.sleep(for: .milliseconds(200))
        }
        let one = try #require(found)
        #expect(stopped(one.id) == true)
        let size = Machine.programs().first { $0.id == one.id }?.memory ?? 0
        try await Task.sleep(for: .milliseconds(500))
        #expect(Machine.programs().first { $0.id == one.id }?.memory == size)
        #expect(size < 2.4 * gigabyte)
        #expect(await Signals.end(one.id, started: one.started))
    }

    private func sleeper() throws -> (Process, UInt64) {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sleep")
        process.arguments = ["60"]
        try process.run()
        return (process, try #require(Machine.programs().first { $0.id == process.processIdentifier }).started)
    }
    private func stopped(_ id: Int32) -> Bool? { Machine.programs().first { $0.id == id }?.stopped }

    @Test func `A program is paused, runs on, and is ended`() async throws {
        let (process, started) = try sleeper(), id = process.processIdentifier
        #expect(Signals.pause(id, started: started))
        try await Task.sleep(for: .milliseconds(100))
        #expect(stopped(id) == true)
        #expect(Signals.resume(id, started: started))
        try await Task.sleep(for: .milliseconds(100))
        #expect(stopped(id) == false)
        _ = Signals.pause(id, started: started)
        #expect(await Signals.end(id, started: started))
        process.waitUntilExit()
    }

    @Test func `Another program with the same number gets no signal`() throws {
        let (process, started) = try sleeper()
        defer { process.terminate() }
        #expect(!Signals.pause(process.processIdentifier, started: started + 1))
        #expect(stopped(process.processIdentifier) == false)
    }

    @Test func `The numbers of this Mac make sense`() throws {
        let memory = try #require(Machine.memory())
        #expect(memory.held > memory.total * 0.02 && memory.held < memory.total * 1.5)
        let own = try #require(Machine.programs().first { $0.id == getpid() })
        #expect((own.memory ?? 0) > 1_000_000 && own.started > 0 && own.group > 0)
        #expect(Machine.folder(getpid()) == FileManager.default.currentDirectoryPath)
        #expect(try #require(Machine.jobs()).count > 10)
        let before = try #require(Machine.counters()), programs = Machine.programs()
        let end = Date() + 0.5
        while Date() < end {}
        let ticks = try #require(Machine.counters()).ticks(since: before)
        #expect(ticks.busy > 0)
        // The system counts this time in ticks and not in nanoseconds, so a wrong unit would be off by 40 times.
        let used = gains(programs, Machine.programs())[getpid()] ?? 0
        #expect(used > 0.3 && used < 5)
    }
}
