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

    // spectra-scenario: usage-groups / launchd started the helper / a page of a browser
    @Test func `A page of a browser counts to the browser and not to the system`() {
        let programs = [Program(id: 10, parent: 1, path: "/Applications/Browser.app/Contents/MacOS/Browser", used: 0, memory: gigabyte),
                        Program(id: 11, parent: 1, path: "/System/Library/Frameworks/WebKit.framework/XPCServices/Page.xpc/Page", used: 0, memory: 3 * gigabyte, responsible: 10)]
        let all = usages(programs, programs, seconds: 1, busy: 0) { _ in nil }
        let browser = all.first { $0.name == "Browser" }, system = all.first { $0.kind == .system }
        #expect(browser?.kind == .app && browser?.programs == 2 && browser?.memory == 4 * gigabyte)
        #expect(system?.programs == 0 && system?.memory == 0)
    }

    // spectra-scenario: usage-groups / the helper works for a part of an app or of a session / two tools with somebody above them
    @Test func `A helper that works for a tool counts to the session or the app above the tool`() {
        let programs = [Program(id: 10, parent: 1, path: claude), Program(id: 11, parent: 10, path: "/bin/zsh"), Program(id: 12, parent: 1, path: "/usr/libexec/helper", used: 0, responsible: 11),
                        Program(id: 20, parent: 1, path: "/Applications/Big.app/Contents/MacOS/Big", used: 0), Program(id: 21, parent: 20, path: "/bin/zsh"),
                        Program(id: 22, parent: 1, path: "/usr/libexec/helper", used: 0, responsible: 21)]
        let origins = Origins(programs) { $0 == 10 ? "/work/alpha" : nil }
        #expect(origins.origin(programs[2]) == .init(kind: .session, name: "alpha", place: "/work/alpha"))
        #expect(origins.origin(programs[5]) == .init(kind: .app, name: "Big"))
    }

    // spectra-scenario: usage-groups / the use of the program cannot be read / a service of another user
    @Test func `A program whose use cannot be read counts to the app it works for, or to the system`() {
        let app = Program(id: 10, parent: 1, path: "/Applications/Big.app/Contents/MacOS/Big", used: 0)
        func origin(_ answer: Int32?) -> Origins.Origin {
            let service = Program(id: 11, parent: 1, path: "/opt/service", responsible: answer)
            return Origins([app, Program(id: 20, parent: 1, path: claude), service]) { $0 == 20 ? "/work/alpha" : nil }.origin(service)
        }
        #expect(origin(10) == .init(kind: .app, name: "Big"))
        #expect(origin(nil) == .init(kind: .system, name: "系統"))
        #expect(origin(20) == .init(kind: .session, name: "alpha", place: "/work/alpha"))
    }

    // spectra-scenario: usage-groups / the list is read / an answer and no answer
    @Test func `For whom a program works is read with the list`() {
        let asked = Machine.programs { $0 == getpid() ? 7 : nil }
        #expect(asked.filter { $0.responsible != nil }.map(\.id) == [getpid()])
        #expect(asked.first { $0.id == getpid() }?.responsible == 7)
        #expect(asked.contains { $0.id == getppid() })
        let own = Machine.programs().first { $0.id == getpid() }
        #expect(own != nil && own?.responsible == Machine.responsible(getpid()))
    }

    // spectra-scenario: usage-groups / the number belongs to a later program / an app that started before or after the helper
    @Test func `A program that started later is not the one that a helper works for`() {
        func origin(app: UInt64, helper: UInt64) -> Origins.Origin {
            let programs = [Program(id: 10, parent: 1, path: "/Applications/Big.app/Contents/MacOS/Big", used: app == 0 ? nil : 0, started: app),
                            Program(id: 11, parent: 1, path: "/usr/libexec/helper", used: helper == 0 ? nil : 0, started: helper, responsible: 10)]
            return Origins(programs) { _ in nil }.origin(programs[1])
        }
        let big = Origins.Origin(kind: .app, name: "Big")
        #expect(origin(app: 100, helper: 200) == big)
        #expect(origin(app: 200, helper: 200) == big)
        #expect(origin(app: 300, helper: 200) == .init(kind: .system, name: "系統"))
        // 0 is a start that cannot be read, and then the use cannot be read either.
        #expect(origin(app: 300, helper: 0) == big)
        #expect(origin(app: 0, helper: 200) == big)
    }

    // spectra-scenario: usage-groups / neither an app nor a session is found / four answers that lead to neither
    @Test(arguments: [nil, 10, 99, 11] as [Int32?]) func `A helper for whom no app is found counts to the system`(answer: Int32?) {
        let programs = [Program(id: 10, parent: 1, path: "/usr/libexec/helper", used: 0, responsible: answer), Program(id: 11, parent: 1, path: "/usr/libexec/other", used: 0)]
        #expect(Origins(programs) { _ in nil }.origin(programs[0]) == .init(kind: .system, name: "系統"))
    }

    // spectra-scenario: usage-groups / the answer names another app / three programs that work for a terminal
    @Test func `What a program shows itself comes before the program it works for`() {
        let programs = [Program(id: 10, parent: 1, path: "/Applications/Terminal.app/Contents/MacOS/Terminal", used: 0), Program(id: 20, parent: 1, path: "/Applications/Big.app/Contents/MacOS/Big", used: 0),
                        Program(id: 21, parent: 20, path: "/usr/libexec/helper", used: 0, responsible: 10), Program(id: 30, parent: 1, path: "/opt/tool", used: 0, responsible: 10),
                        Program(id: 31, parent: 1, path: "/usr/bin/ssh", used: 0, responsible: 10)]
        let origins = Origins(programs) { _ in nil }
        #expect(origins.origin(programs[2]) == .init(kind: .app, name: "Big"))
        #expect(origins.origin(programs[3]) == .init(kind: .other, name: "tool"))
        #expect(origins.origin(programs[4]) == .init(kind: .other, name: "ssh"))
    }

    // spectra-scenario: usage-groups / macOS is asked about a process that is not there / a number that no process has
    @Test(.enabled(if: Machine.responsibleFor != nil)) func `Nobody is named for a process that is not there`() {
        #expect(Machine.responsible(99_999_999) == nil)
    }

    @Test func `Only the number of a program is taken for an answer`() {
        #expect(Machine.responsible(7) { _ in -1 } == nil)
        #expect(Machine.responsible(7) { _ in 0 } == nil)
        #expect(Machine.responsible(7) { $0 + 1 } == 8)
        #expect(Machine.responsible(7, ask: nil) == nil)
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

@Suite struct MemoryLineTests {
    private func minutes(_ held: [Double], from start: Double = 0) -> [Minute] {
        held.enumerated().map { Minute(time: Date(timeIntervalSinceReferenceDate: start + Double($0) * 60), cores: 1, held: $1, usages: []) }
    }

    @Test func `Small ups and downs are smoothed, and a level stays where it is`() throws {
        let line = try #require(smoothLines(minutes((0..<60).map { 80 + ($0 % 2 == 0 ? 1 : -1) }), of: \.held).first)
        #expect(line.count == 60 && line.allSatisfy { abs($0.value - 80) < 0.6 })
        #expect(smoothLines(minutes(Array(repeating: 70, count: 9)), of: \.held).first?.allSatisfy { abs($0.value - 70) < 1e-9 } == true)
    }

    /// That memory is gone within minutes is what the line is for.
    @Test func `A step stays a step`() throws {
        let line = try #require(smoothLines(minutes(Array(repeating: 100, count: 30) + Array(repeating: 60, count: 30)), of: \.held).first)
        #expect(line[24].value > 99 && line[35].value < 61)
    }

    @Test func `Nothing goes across a time without a record`() {
        let lines = smoothLines(minutes([100, 100, 100]) + minutes([20, 20, 20], from: 3_600) + minutes([50], from: 9_000), of: \.held)
        #expect(lines.map(\.count) == [3, 3, 2])
        #expect(lines[0].allSatisfy { abs($0.value - 100) < 1e-9 } && lines[1].allSatisfy { abs($0.value - 20) < 1e-9 } && lines[2].allSatisfy { $0.value == 50 })
    }
}

@Suite struct OrderTests {
    private func usage(_ name: String, _ cores: Double, _ memory: Double) -> Usage { Usage(kind: .app, name: name, cores: cores, memory: memory, programs: 1) }
    private func names(_ order: Order, limit: Int = 8) -> [String] {
        // Of 10 cores and 100 GB.
        let all = [usage("both", 3, 30), usage("busy", 5, 1), usage("large", 0, 40), usage("light", 0.06, 0.1), usage("idle", 0, 0.2)]
        return ranked(all, by: order, cores: 10, memory: 100, limit: limit).shown.map(\.name)
    }

    /// The larger of the two parts counts, not their sum: the sum would put "both" first.
    @Test func `Much of either comes first`() { #expect(names(.mixed) == ["busy", "large", "both", "light"]) }

    @Test func `Each column has its own order, without those that use none of it`() {
        #expect(names(.cores) == ["busy", "both", "light"])
        #expect(names(.memory) == ["large", "both", "busy"])
    }

    @Test func `What is not shown is in the rest`() {
        let all = (1...5).map { usage("\($0)", Double($0), 0) }
        let (shown, rest) = ranked(all, by: .mixed, cores: 10, memory: 100, limit: 2)
        #expect(shown.map(\.name) == ["5", "4"] && Set(rest.map(\.name)) == ["1", "2", "3"])
    }

    @Test func `A column that is chosen again gives the mixed order back`() {
        #expect(Order.mixed.choosing(.memory) == .memory && Order.memory.choosing(.cores) == .cores && Order.cores.choosing(.cores) == .mixed)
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

        // What they use is measured anew each time, with what they started.
        var later = servers
        for index in later.indices { later[index].used = 1; later[index].memory = 7 }
        var helper = servers[0]
        (helper.id, helper.parent, helper.used, helper.memory) = (99, servers[0].id, 3, 1)
        var helperLater = helper
        helperLater.used = 5
        let measured = found.findings[0].measured([session] + later + [helperLater], before: [session] + servers + [helper], seconds: 2)
        #expect(measured.cores == 2 && measured.memory == 15 && measured.ids == found.findings[0].ids)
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
        // That hardly any is left is told all the same.
        #expect(run(rate: 2, upTo: 12, free: 13.5)?.2 == .short)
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
        // Only that hardly any is left.
        #expect(guardian.judge([old], memory, now: start) == [.short])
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
        for (second, size) in [20, 0.1, 14, 20].enumerated() { #expect(guardian.judge([program(size)], memory, now: start + Double(second)) == (second == 0 ? [.short] : [])) }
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

/// Many programs that one job started, each too small to be named by itself.
@Suite struct JobTests {
    private let start = Date(timeIntervalSinceReferenceDate: 0), total = 128 * gigabyte
    private let claude = Program(id: 50, parent: 40, path: "/x/claude", used: 1, memory: gigabyte, started: 50)
    private let terminal = Program(id: 40, parent: 1, path: "/Applications/Term.app/a", used: 1, memory: gigabyte, started: 40)

    private func program(_ id: Int32, below parent: Int32, _ size: Double, path: String = "/opt/lean", age: Double? = nil) -> Program {
        Program(id: id, parent: parent, path: path, used: 1, memory: size * gigabyte, age: age, started: UInt64(id))
    }
    private func memory(free: Double) -> Memory { Memory(total: total, held: total - free * gigabyte) }
    /// `lake` below a session, with 18 compilers that grow together, and a server of the session that does not.
    private func build(_ size: Double) -> [Program] {
        [terminal, claude, program(60, below: 50, 0.1, path: "/opt/lake"), program(61, below: 50, 0.5, path: "/opt/server")] + (0..<18).map { program(100 + $0, below: 60, size) }
    }
    private func judge(_ guardian: inout MemoryGuard, _ programs: [Program], free: Double, _ second: Double) -> [MemoryGuard.Verdict] {
        guardian.judge(programs, memory(free: free), now: start + second)
    }
    private func jobs(_ verdicts: [MemoryGuard.Verdict]) -> [Job] { verdicts.compactMap { if case .together(let job) = $0 { job } else { nil } } }
    private func job(_ verdicts: [MemoryGuard.Verdict]) -> Job? { verdicts.count == 1 ? jobs(verdicts).first : nil }

    @Test func `Compilers that use up the memory together are found, and only they`() throws {
        var guardian = MemoryGuard()
        #expect(judge(&guardian, build(1), free: 40, 0) == [])
        let found = try #require(job(judge(&guardian, build(2.5), free: 13, 2)))
        #expect(found.root.id == 60)
        #expect(Set(found.members.map(\.id)) == Set(100..<118))
        #expect(found.memory == 45 * gigabyte)
    }

    @Test func `While much is left they are left alone`() {
        var guardian = MemoryGuard()
        #expect(judge(&guardian, build(1), free: 80, 0) == [])
        #expect(judge(&guardian, build(2.5), free: 53, 2) == [])
    }

    /// The compilers end and new ones start, as in every build. Together they hold as much as before.
    @Test func `Programs that come and go have not grown`() {
        var guardian = MemoryGuard()
        for second in 0..<20 {
            let compilers = (0..<18).map { program(Int32(100 + 18 * second) + $0, below: 60, 1.5, age: 0.5) }
            #expect(judge(&guardian, [terminal, claude, program(60, below: 50, 0.1, path: "/opt/lake")] + compilers, free: 14 + Double(second % 2) * 0.1, Double(second)) == [])
        }
    }

    @Test func `Two commands of one session are two jobs, and the session itself is none`() throws {
        func programs(_ size: Double) -> [Program] {
            [terminal, claude] + [60, 70].flatMap { root in [program(root, below: 50, 0.1, path: "/opt/make")] + (1...6).map { program(root + $0, below: root, size) } }
        }
        var guardian = MemoryGuard()
        #expect(judge(&guardian, programs(1), free: 30, 0) == [])
        let found = jobs(judge(&guardian, programs(2.4), free: 13, 2))
        #expect(Set(found.map(\.root.id)) == [60, 70] && found.allSatisfy { $0.members.count == 6 })
    }

    @Test func `What a session inside another one does is not of the outer one`() throws {
        func programs(_ size: Double) -> [Program] {
            [terminal, claude, program(60, below: 50, 0.1, path: "/bin/zsh"), program(70, below: 60, 1, path: "/y/claude")]
                + (1...8).map { program(100 + $0, below: 60, size) } + (1...8).map { program(200 + $0, below: 70, size * 0.8) }
        }
        var guardian = MemoryGuard()
        _ = judge(&guardian, programs(1), free: 30, 0)
        let found = jobs(judge(&guardian, programs(2.4), free: 11, 2))
        #expect(found.count == 9 || found.allSatisfy { job in Set(job.members.map { $0.id / 100 }).count == 1 })
        #expect(found.contains { $0.root.id == 60 && $0.members.count == 8 })
    }

    /// The one that grows most is too small alone, and another job grows more but holds little.
    @Test func `A job is not missed because of a smaller one`() throws {
        func programs(_ one: Double, _ other: Double, _ small: Double) -> [Program] {
            [terminal, claude, program(60, below: 50, 0.1, path: "/opt/make"), program(61, below: 60, one), program(62, below: 60, other), program(63, below: 60, other),
             program(80, below: 50, 0.1, path: "/opt/quick"), program(81, below: 80, small)]
        }
        var guardian = MemoryGuard()
        _ = judge(&guardian, programs(8, 2, 0.1), free: 20, 0)
        let found = try #require(job(judge(&guardian, programs(10, 2.1, 6), free: 12, 2)))
        #expect(found.root.id == 60 && found.members.map(\.id) == [61, 62, 63])
    }

    @Test func `Small programs that suddenly are large have grown`() throws {
        func programs(_ size: Double) -> [Program] { [claude, program(60, below: 50, 0.01, path: "/opt/make")] + (1...4).map { program(100 + $0, below: 60, size, age: 5_000) } }
        var guardian = MemoryGuard()
        _ = judge(&guardian, programs(0.005), free: 26, 0)
        #expect(job(judge(&guardian, programs(4), free: 10, 2))?.members.count == 4)
    }

    @Test func `One that is paused is not told of as one that goes on`() {
        func programs(_ large: Double, _ small: Double) -> [Program] { [claude, program(60, below: 50, 0.01, path: "/opt/make"), program(61, below: 60, large), program(62, below: 60, small)] }
        var guardian = MemoryGuard()
        _ = judge(&guardian, programs(33, 4), free: 26, 0)
        #expect(job(judge(&guardian, programs(33.8, 4.8), free: 12, 1))?.members.map(\.id) == [61, 62])
    }

    @Test func `One that somebody else stopped does not keep the last word back`() {
        var other = program(300, below: 1, 2, path: "/opt/debugged")
        other.stopped = true
        var guardian = MemoryGuard()
        #expect(judge(&guardian, [other], free: 8, 0) == [.short])
    }

    @Test func `The answer of the user holds for what the job starts later`() {
        var guardian = MemoryGuard()
        _ = judge(&guardian, build(1), free: 40, 0)
        #expect(job(judge(&guardian, build(2.5), free: 13, 2)) != nil)
        guardian.allowJob(60, started: 60)
        let later = build(2.5) + (0..<10).map { program(200 + $0, below: 60, 0.6, age: 1) }
        #expect(judge(&guardian, later, free: 7, 4).allSatisfy { $0 == .short })
    }

    @Test func `What is paused already is not named again`() {
        var guardian = MemoryGuard()
        _ = judge(&guardian, build(1), free: 40, 0)
        _ = judge(&guardian, build(2.5), free: 13, 2)
        let paused = build(2.5).map { one in
            var one = one
            one.stopped = one.id >= 100
            return one
        }
        #expect(judge(&guardian, paused, free: 12, 3) == [])
        #expect(judge(&guardian, paused, free: 12, 4) == [])
    }

    @Test func `When nobody in particular uses it up, that is told once`() {
        func programs(_ size: Double) -> [Program] { (0..<30).map { program(100 + $0, below: 1, size, path: "/opt/p\($0)") } }
        var guardian = MemoryGuard()
        #expect(judge(&guardian, programs(3), free: 20, 0) == [])
        #expect(judge(&guardian, programs(3.3), free: 11, 2) == [.short])
        #expect(judge(&guardian, programs(3.4), free: 8, 4) == [])
        // After there was enough again, it is news again.
        #expect(judge(&guardian, programs(2), free: 50, 20) == [])
        #expect(judge(&guardian, programs(3.4), free: 8, 60) == [.short])
    }

    @Test func `Those that were paused together are asked about together`() {
        let session = Paused(program(60, below: 50, 12, path: "/opt/duckdb"), origin: "A", time: start)
        let root = program(60, below: 50, 0.1, path: "/opt/lake")
        let members = (0..<3).map { Paused(program(100 + $0, below: 60, 2, path: $0 == 0 ? "/opt/cc" : "/opt/lean"), origin: "A", time: start + Double($0), job: root) }
        let asked = questions([session] + members)
        #expect(asked.map(\.name) == ["duckdb", "lean 等 3 個程式"])
        #expect(asked[1].memory == 6 * gigabyte && asked[1].members == members && asked[1].time == start)
        #expect(Set(asked.map(\.id)).count == 2)
    }

    @Test func `A list of the version before can still be read`() throws {
        let file = FileManager.default.temporaryDirectory.appending(path: "paused-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: file) }
        try Data(#"[{"id":7,"started":8,"name":"a","origin":"b","memory":9,"time":10}]"#.utf8).write(to: file)
        #expect(Paused.load(file).map(\.id) == [7])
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
    @Test func `The times of the axis are round, and few`() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Taipei"))
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 28, hour: 6, minute: 58)))
        func hours(_ length: Double) -> [Double] { timeTicks(from: start, to: start + length * 3600, calendar: calendar).map { $0.timeIntervalSince(calendar.startOfDay(for: start)) / 3600 } }
        #expect(hours(6) == [7, 8, 9, 10, 11, 12])
        #expect(hours(24) == [8, 12, 16, 20, 24, 28])
        #expect(hours(1) == [7, 7.25, 7.5, 7.75] || hours(1).count <= 7)
        #expect(hours(0).isEmpty)
    }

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

    @Test func `What is never deleted goes to a file for each month, once, also when the app was away`() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "history.jsonl")
        var history = History(file, kept: 3600, archives: true, now: minute(0).time)
        for time in 0..<300 { try history.add(minute(Double(time))) }
        // More than a month later.
        let later = 60.0 * 24 * 40
        history = History(file, kept: 3600, archives: true, now: minute(later).time)
        #expect(history.minutes.isEmpty)
        try history.add(minute(later))
        for time in 1..<130 { try history.add(minute(later + Double(time))) }
        #expect(history.archived.count == 2)
        let texts = try (history.archived + [file]).map { try String(contentsOf: $0, encoding: .utf8) }
        let times = try texts.joined().split(separator: "\n").map { try JSONDecoder().decode(Minute.self, from: Data($0.utf8)).time }
        #expect(times.count == 430 && Set(times).count == 430)
        #expect(try history.archived.allSatisfy { try FileManager.default.attributesOfItem(atPath: $0.path)[.posixPermissions] as? Int == 0o600 })
        try history.deleteArchived()
        #expect(history.archived.isEmpty && FileManager.default.fileExists(atPath: file.path))
    }

    @Test func `With a shorter time to keep, the older ones leave the file with the next minute`() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = folder.appending(path: "history.jsonl")
        var history = History(file, kept: 24 * 3600, now: minute(0).time)
        for time in 0..<700 { try history.add(minute(Double(time))) }
        #expect(history.minutes.count == 700)
        history.kept = 3600
        #expect(history.minutes.count == 700)
        try history.add(minute(700))
        #expect(history.minutes.count == 61)
        #expect(try String(contentsOf: file, encoding: .utf8).split(separator: "\n").count == 61)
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

    /// Six programs of one shell take 300 MB each, as if this were a Mac of 8 GB. None of them is large enough by itself.
    @Test func `A job is found by what its programs take together, is paused, and is ended`() async throws {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/sh")
        process.arguments = ["-c", "for i in 1 2 3 4 5 6; do perl -e 'my @a; for (1..30) { push @a, \"x\" x 10_000_000; select(undef, undef, undef, 0.1) } sleep 20' & done; wait"]
        try process.run()
        let root = process.processIdentifier
        defer { for one in Machine.programs() where one.parent == root { kill(one.id, SIGKILL) } }
        var guardian = MemoryGuard(), found: Job?
        for _ in 0..<60 where found == nil {
            let programs = Machine.programs().filter { $0.id == root || $0.parent == root }
            let memory = Memory(total: 8 * gigabyte, held: 6 * gigabyte + programs.reduce(0) { $0 + ($1.memory ?? 0) })
            for verdict in guardian.judge(programs, memory, now: Date()) { if case .together(let job) = verdict { found = job } }
            if found == nil { try await Task.sleep(for: .milliseconds(200)) }
        }
        let job = try #require(found)
        // On a busy Mac some have not begun yet, and are not paused for that. Three are needed to be large enough.
        #expect(job.root.id == root && job.members.count >= 3 && job.members.allSatisfy { $0.parent == root })
        #expect(job.members.allSatisfy { Signals.pause($0.id, started: $0.started) })
        try await Task.sleep(for: .milliseconds(200))
        #expect(job.members.allSatisfy { stopped($0.id) == true } && stopped(root) == false)
        for one in job.members { #expect(await Signals.end(one.id, started: one.started)) }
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

@Suite struct GraphicsTests {
    @Test func `Only what was used in between counts`() {
        let before = Graphics(used: [1: 10, 2: 5, 3: 7]), now = Graphics(used: [1: 11, 2: 5, 3: 2, 4: 100])
        // The second did nothing, the third closed a connection, and of the fourth nothing is known from before.
        #expect(now.parts(since: before, seconds: 2) == [1: 0.5])
        #expect(now.parts(since: before, seconds: 0) == [:])
        #expect(now.parts(since: before, seconds: 0.5) == [1: 1])
    }

    @Test func `A group has what its programs use`() {
        let list = [Program(id: 10, parent: 1, path: "/Applications/Film.app/Contents/MacOS/Film", used: 0), Program(id: 11, parent: 10, path: "/tmp/helper", used: 0)]
        let film = usages(list, list, seconds: 1, busy: 0, graphics: [10: 0.25, 11: 0.5]) { _ in nil }.first { $0.name == "Film" }
        #expect(film?.graphics == 0.75)
    }

    @Test func `Much of the graphics processor comes first too`() {
        let all = [Usage(kind: .app, name: "busy", cores: 5, memory: 0, programs: 1), Usage(kind: .app, name: "film", cores: 0, memory: 0, graphics: 0.9, programs: 1)]
        #expect(ranked(all, by: .mixed, cores: 10, memory: 100, limit: 8).shown.map(\.name) == ["film", "busy"])
        #expect(ranked(all, by: .graphics, cores: 10, memory: 100, limit: 8).shown.map(\.name) == ["film"])
    }

    @Test func `The process is read from its connection`() {
        #expect(Machine.process("pid 429, WindowServer") == 429)
        #expect(Machine.process("WindowServer") == nil && Machine.process("pid , x") == nil)
    }

    @Test func `Minutes without the number are a gap in the line`() {
        let minutes = [nil, nil, 0.2, 0.2, 0.2].enumerated().map { Minute(time: Date(timeIntervalSinceReferenceDate: Double($0) * 60), cores: 1, held: 1, graphics: $1, usages: []) }
        #expect(smoothLines(minutes, of: \.graphics).map(\.count) == [3] && smoothLines(minutes, of: \.held).map(\.count) == [5])
    }

    @Test func `Ten seconds at full load stay a peak, which the mean of the minute would hide`() throws {
        let beats = Data((0..<120).map { UInt8((60..<80).contains($0) ? 100 : 20) })
        let line = try #require(pulseLines(beating([nil, beats, nil]), bandwidth: 5, pulse: \.processorPulse, mean: \.cores).first)
        let peak = try #require(line.max { $0.value < $1.value })
        #expect(peak.value > 0.7 && abs(peak.time.timeIntervalSinceReferenceDate - 35) <= 5)
        #expect(line.count == 36 && line.last?.time.timeIntervalSinceReferenceDate == 120)
    }

    @Test func `The line is what a Gaussian kernel gives, up to its ends`() throws {
        let beats = (0..<240).map { UInt8(($0 * 37) % 101) }
        let line = try #require(pulseLines(beating([Data(beats[..<120]), Data(beats[120...])]), bandwidth: 5, pulse: \.processorPulse, mean: \.cores).first)
        #expect(line.count == 24)
        for point in line {
            // Beat 119 is at the end of the first minute, at 0.
            let weighted = beats.enumerated().map { (weight: exp(-pow((Double($0 - 119) * 0.5 - point.time.timeIntervalSinceReferenceDate) / 5, 2) / 2), value: Double($1) / 100) }
            let direct = weighted.reduce(0) { $0 + $1.weight * $1.value } / weighted.reduce(0) { $0 + $1.weight }
            #expect(abs(point.value - direct) < 0.001)
        }
    }

    @Test func `A level stays where it is, also when beats are missing`() throws {
        let line = try #require(pulseLines(beating([113, 3, 118].map { Data(repeating: 40, count: $0) }), bandwidth: 5, pulse: \.processorPulse, mean: \.cores).first)
        #expect(line.allSatisfy { abs($0.value - 0.4) < 1e-9 })
    }

    @Test func `Means alone are joined by a straight line, not by steps`() throws {
        let minutes = [0.2, 0.2, 0.8, 0.8].enumerated().map { Minute(time: Date(timeIntervalSinceReferenceDate: Double($0) * 60), cores: $1, held: 1, usages: []) }
        let line = try #require(pulseLines(minutes, bandwidth: 5, pulse: \.processorPulse, mean: \.cores).first)
        let middle = try #require(line.min { abs($0.time.timeIntervalSinceReferenceDate - 90) < abs($1.time.timeIntervalSinceReferenceDate - 90) })
        #expect(abs(middle.value - 0.5) < 0.01)
    }

    @Test func `A single minute is a line too, and a gap is none`() {
        #expect(pulseLines(beating([nil]), bandwidth: 5, pulse: \.processorPulse, mean: \.cores).map(\.count) == [12])
        let all = beating(Array(repeating: Data([50]), count: 6))
        #expect(pulseLines([all[0], all[1], all[5]], bandwidth: 5, pulse: \.processorPulse, mean: \.cores).count == 2)
        #expect(pulseLines(all, bandwidth: 5, pulse: \.graphicsPulse, mean: \.graphics).isEmpty)
    }

    @Test func `The beats are kept in the record`() throws {
        let one = beating([Data([1, 100])])[0]
        #expect(try JSONDecoder().decode(Minute.self, from: JSONEncoder().encode(one)) == one)
    }

    @Test func `A whole day has no more points than the chart has room for, and keeps its peaks`() {
        let day = beating((0..<1_440).map { minute in Data((0..<120).map { minute == 700 && (60..<80).contains($0) ? 100 : 20 }) })
        let points = pulseLines(day, bandwidth: 5, pulse: \.processorPulse, mean: \.cores).flatMap(\.self)
        #expect(points.count <= 4_330 && points.contains { $0.value > 0.7 } && points.map(\.time) == points.map(\.time).sorted())
    }

    @Test func `Six hours are smoothed in no time`() {
        let all = beating((0..<360).map { minute in Data((0..<120).map { UInt8(($0 * 37 + minute) % 101) }) })
        let took = ContinuousClock().measure { #expect(pulseLines(all, bandwidth: 5, pulse: \.processorPulse, mean: \.cores).first?.count == 4_320) }
        #expect(took < .seconds(1))
    }

    /// One minute after the other, with a mean of 0.33.
    private func beating(_ beats: [Data?]) -> [Minute] {
        beats.enumerated().map { Minute(time: Date(timeIntervalSinceReferenceDate: Double($0) * 60), cores: 0.33, held: 1, processorPulse: $1, usages: []) }
    }

    @Test func `A record of an older version has no such number`() throws {
        let old = Data(#"{"time":0,"cores":1,"held":2,"top":[]}"#.utf8)
        #expect(try JSONDecoder().decode(Minute.self, from: old).graphics == nil)
    }
}
