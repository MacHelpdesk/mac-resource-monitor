import Foundation

/// The servers that sessions of Claude Code keep running: the programs that a session started directly, each with what it
/// started in turn, once it has run for ten minutes. Commands of the agent, which run in a shell with `-c`, are none, and
/// neither is Claude Code itself.
public struct Residents: Sendable {
    /// All copies of what has one name, in all sessions.
    public struct Server: Equatable, Sendable {
        public var name: String
        public var copies = 0, programs = 0
        public var cores = 0.0, memory = 0.0
    }

    public struct Finding: Equatable, Sendable {
        public enum Kind: Equatable, Sendable {
            /// The same program with the same arguments, more than once in each of so many sessions.
            case twice(sessions: Int)
            /// It runs without a parent, and a session has the same one.
            case left
        }
        public var kind: Kind
        public var name: String
        public var ids: [Int32]
        /// Of all these copies, with what they started.
        public var memory: Double
        /// Known only once it was measured.
        public var cores = 0.0

        /// By this it is remembered that it was told. Programs of the same name in other places are others.
        public var key: String

        /// With what the copies use now. That changes all the time, while who runs twice is looked for once a minute.
        public func measured(_ programs: [Program], before: [Program], seconds: Double) -> Finding {
            let byID = Dictionary(programs.map { ($0.id, $0) }) { first, _ in first }
            let children = childrenByParent(programs, in: byID)
            let all = ids.compactMap { byID[$0] }.flatMap { tree($0, children) }, used = seconds > 0 ? gains(before, programs) : [:]
            var new = self
            new.memory = all.reduce(0) { $0 + ($1.memory ?? 0) }
            new.cores = seconds > 0 ? all.reduce(0) { $0 + (used[$1.id] ?? 0) } / seconds : 0
            return new
        }
    }

    public var sessions = 0
    public var servers: [Server] = []
    public var findings: [Finding] = []

    /// What is younger may be a hook, or a server that a session has just started anew.
    static let settled: Double = 600

    /// A long-running hook may start once per background command. Look for simultaneous launches within a session.
    static let launchWindow: Double = 30

    // Cache only process identities, never arguments. A stale finding must not charge a replacement process for a minute.
    private var watched: [Int32: (parent: Int32, started: UInt64)] = [:]

    public func needsRefresh(_ programs: [Program]) -> Bool {
        guard !watched.isEmpty else { return false }
        var remaining = watched
        for one in programs {
            guard let old = remaining.removeValue(forKey: one.id) else { continue }
            if old.parent != one.parent || old.started != one.started { return true }
        }
        return !remaining.isEmpty
    }

    /// What the servers use is known only with an earlier list of programs.
    public init(_ programs: [Program], before: [Program] = [], seconds: Double = 0, arguments: (Int32) -> [String]?) {
        struct Copy: Hashable {
            var path: String, line: [String]
            /// Byte by byte: two texts that look the same can be two settings.
            private var bytes: [[UInt8]] { ([path] + line).map { Array($0.utf8) } }
            static func == (one: Copy, other: Copy) -> Bool { one.bytes == other.bytes }
            func hash(into hasher: inout Hasher) { hasher.combine(bytes) }
        }
        /// What the program was started as says little, except when npm has written there what it runs, or when the file is
        /// gone: the system has no path then, and all such programs would be the same one.
        func copy(_ path: String, _ line: [String]) -> Copy {
            Copy(path: path, line: path.isEmpty || line.first?.hasPrefix("npm ") == true ? line : [""] + line.dropFirst())
        }
        let byID = Dictionary(programs.map { ($0.id, $0) }) { first, _ in first }
        let used = seconds > 0 ? gains(before, programs) : [:]
        let children = childrenByParent(programs, in: byID)

        /// What a shell script or a package runner started in its place, when that is one program. Launchers can be nested.
        func real(_ root: Program) -> (program: Program, line: [String]?)? {
            var program = root
            for depth in 0...8 {
                let path = program.path, line = arguments(program.id)
                if depth == 0, let line, isCommand(path, line) { return nil }
                // Check each launcher before following it. Do not search arbitrary arguments for hook names.
                if inHooks(path) || inHooks(script(path, line ?? []) ?? "") { return nil }
                guard depth < 8, let line, isLauncher(path, line),
                      let below = children[program.id], below.count == 1 else { return (program, line) }
                program = below[0]
            }
            return nil
        }
        func memory(_ ids: [Int32]) -> Double { ids.compactMap { byID[$0] }.flatMap { tree($0, children) }.reduce(0) { $0 + ($1.memory ?? 0) } }

        var byName: [String: Server] = [:], held: [Copy: [Int32]] = [:]
        var twice: [String: (name: String, sessions: Set<Int32>, ids: [Int32])] = [:]
        for session in programs where session.isClaudeCode {
            var copies: [Copy: [(id: Int32, age: Double)]] = [:], keeps = false
            for program in children[session.id] ?? [] where !program.isClaudeCode {
                guard let age = program.age, age >= Self.settled, let (inner, line) = real(program) else { continue }
                let path = inner.path
                // A script that started Claude Code: that is another session.
                if inner.isClaudeCode { continue }
                keeps = true
                let name = serverName(path, line ?? []), all = tree(program, children)
                var server = byName[name] ?? Server(name: name)
                server.copies += 1
                server.programs += all.count
                server.memory += all.reduce(0) { $0 + ($1.memory ?? 0) }
                if seconds > 0 { server.cores += all.reduce(0) { $0 + (used[$1.id] ?? 0) } / seconds }
                byName[name] = server
                if let line {
                    let identity = copy(path, line)
                    held[identity, default: []].append(program.id)
                    copies[identity, default: []].append((program.id, age))
                }
            }
            if keeps { sessions += 1 }
            for (copy, launches) in copies where launches.count > 1 {
                // A copy qualifies if either neighbour is close. Isolated starts must not inflate the count or totals.
                let sorted = launches.sorted { $0.age < $1.age }
                var ids: Set<Int32> = []
                for (a, b) in zip(sorted, sorted.dropFirst()) where b.age - a.age <= Self.launchWindow {
                    ids.insert(a.id)
                    ids.insert(b.id)
                }
                guard ids.count > 1 else { continue }
                let key = "twice " + mark(copy.path, copy.line)
                twice[key, default: (serverName(copy.path, copy.line), [], [])].sessions.insert(session.id)
                twice[key]?.ids.append(contentsOf: ids)
            }
        }
        servers = byName.values.sorted { ($1.cores, $1.memory, $0.name) < ($0.cores, $0.memory, $1.name) }

        // A service of the user has no parent either. So it must be what a session has as a server right now.
        var left: [String: (name: String, ids: [Int32])] = [:], witnesses: Set<Int32> = []
        for program in held.isEmpty ? [] : children[1] ?? [] where !program.isClaudeCode && (program.age ?? 0) >= Self.settled {
            guard let (inner, line) = real(program), let line, let matches = held[copy(inner.path, line)] else { continue }
            witnesses.formUnion(matches)
            let path = inner.path
            left["left " + mark(path, line), default: (serverName(path, line), [])].ids.append(program.id)
        }
        findings = twice.map { Finding(kind: .twice(sessions: $1.sessions.count), name: $1.name, ids: $1.ids.sorted(), memory: memory($1.ids), key: $0) }
            .sorted { ($0.name, $0.key) < ($1.name, $1.key) }
            + left.map { Finding(kind: .left, name: $1.name, ids: $1.ids.sorted(), memory: memory($1.ids), key: $0) }
            .sorted { ($0.name, $0.key) < ($1.name, $1.key) }
        // A matching orphan also depends on the continued presence of the session's live copy.
        for id in witnesses.union(findings.flatMap(\.ids)) {
            guard let root = byID[id] else { continue }
            watched[id] = (root.parent, root.started)
            if root.parent > 1, let owner = byID[root.parent] {
                watched[owner.id] = (owner.parent, owner.started)
            }
        }
    }
}

/// A program and all that it started, but no other session of Claude Code.
private func tree(_ top: Program, _ children: [Int32: [Program]]) -> [Program] {
    var all = [top], index = 0, seen: Set = [top.id]
    while index < all.count {
        all += (children[all[index].id] ?? []).filter { !$0.isClaudeCode && seen.insert($0.id).inserted }
        index += 1
    }
    return all
}

private let shells: Set = ["sh", "bash", "zsh", "dash"]
private let runners: Set = ["uv", "uvx", "npx", "bunx"]
private func file(_ path: String) -> String { path.split(separator: "/").last.map(String.init) ?? "" }

private func inHooks(_ path: String) -> Bool {
    path.split(separator: "/").dropLast().contains("hooks")
}

/// A shell with a command in its arguments: that is how the agent runs one.
private func isCommand(_ path: String, _ line: [String]) -> Bool {
    guard shells.contains(file(path)) else { return false }
    var rest = line.dropFirst()
    while let option = rest.popFirst(), option.hasPrefix("-") || option.hasPrefix("+") {
        if option == "--" { return false }
        if ["--rcfile", "--init-file"].contains(option) {
            _ = rest.popFirst()
        } else if !option.hasPrefix("--") {
            if option.hasPrefix("-"), option.contains("c") { return true }
            // Its value comes next.
            if option.hasSuffix("o") || option.hasSuffix("O") { _ = rest.popFirst() }
        }
    }
    return false
}

private func isLauncher(_ path: String, _ line: [String]) -> Bool {
    shells.contains(file(path)) || runners.contains(file(path)) || line.first?.hasPrefix("npm ") == true
}

/// The script that a language, a shell or a runner was started with, when it comes right where it belongs. Any other argument
/// could be a password, so nothing is guessed at after an option that is not known.
private func script(_ path: String, _ line: [String]) -> String? {
    var rest = line.dropFirst()
    func skip(_ options: String...) { while let next = rest.first, options.contains(next) { rest.removeFirst() } }
    let own = file(path)
    if let title = line.first, title.hasPrefix("npm exec ") {
        rest = title.split(separator: " ").map(String.init).dropFirst(2)
        skip("-y", "--yes")
    } else if own.lowercased().hasPrefix("python"), own.dropFirst(6).allSatisfy({ $0.isNumber || $0 == "." }) {
        skip("-u")
        if rest.first == "-m" { rest.removeFirst() }
    } else if ["bun", "deno"].contains(own) {
        if rest.first == "run" { rest.removeFirst() }
    } else if own == "uv" {
        if rest.first == "tool" { rest.removeFirst() }
        guard rest.popFirst() == "run" else { return nil }
    } else if ["uvx", "npx", "bunx"].contains(own) {
        skip("-y", "--yes", "-q")
    } else if !["node", "ruby"].contains(own), !shells.contains(own) {
        return nil
    }
    // An address can hold a password, or a whole program.
    return rest.first.flatMap { $0.hasPrefix("-") || $0.contains(where: ":?=%".contains) ? nil : $0 }
}

/// What a server is called: its file, or that of its script.
func serverName(_ path: String, _ line: [String]) -> String {
    func clean(_ text: String) -> String? {
        let name = file(text)
        let fits = !name.isEmpty && name.count <= 60
            && name.unicodeScalars.allSatisfy { $0.isASCII && ($0.properties.isAlphabetic || (48...57).contains($0.value) || "@._+-".unicodeScalars.contains($0)) }
        return fits ? name : nil
    }
    // The system knows no path any more when the file was deleted. What it was started as is the name then.
    return script(path, line).flatMap(clean) ?? clean(path) ?? line.first.flatMap(clean) ?? "名稱不明的程式"
}

/// The name, and a number for the place of the program and its script, which tells it from others of the same name.
private func mark(_ path: String, _ line: [String]) -> String {
    let hash = (path + "\n" + (script(path, line) ?? "")).utf8.reduce(14_695_981_039_346_656_037 as UInt64) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
    return serverName(path, line) + " " + String(hash, radix: 16)
}
