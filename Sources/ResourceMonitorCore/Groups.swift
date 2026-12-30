import Foundation

/// What a group of programs uses: a session of Claude Code, an app, the system, or a program that belongs to none of them.
public struct Usage: Equatable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case claudeCode, session, app, system, other }
    public var kind: Kind
    public var name: String
    public var cores: Double
    public var memory: Double
    /// The part of the time that it keeps the graphics processor busy.
    public var graphics = 0.0
    public var programs: Int
    /// The sessions of Claude Code.
    public var parts: [Usage] = []
    /// The whole path of the folder of a session. Two folders can have one name.
    public var place = ""
    public var id: String { "\(kind.rawValue) \(name) \(place)" }

    public init(kind: Kind, name: String, cores: Double, memory: Double, graphics: Double = 0, programs: Int, parts: [Usage] = [], place: String = "") {
        (self.kind, self.name, self.cores, self.memory, self.graphics) = (kind, name, cores, memory, graphics)
        (self.programs, self.parts, self.place) = (programs, parts, place)
    }
}

/// Where a program comes from: the nearest Claude Code above it, else the outermost app. A program that has neither, and
/// that is of macOS or does not tell its use, comes from where the program it works for comes from, else from the system. Any
/// other comes from itself.
public struct Origins {
    public struct Origin: Hashable, Sendable {
        public var kind: Usage.Kind
        public var name: String
        public var place = ""

        /// As a person would say it.
        public var text: String { kind == .session ? "Claude Code（\(name)）" : name }
    }
    private let byID: [Int32: Program]
    private let folder: (Int32) -> String?

    public init(_ programs: [Program], folder: @escaping (Int32) -> String?) {
        byID = Dictionary(programs.map { ($0.id, $0) }) { first, _ in first }
        self.folder = folder
    }

    public func origin(_ program: Program) -> Origin {
        if let own = found(from: program) { return own }
        guard program.isOfSystem || program.used == nil else { return Origin(kind: .other, name: program.name) }
        // `launchd` starts the pages of a browser and the helpers of apps, so that nothing above them names the app.
        guard let other = program.responsible.flatMap({ byID[$0] }),
              // Numbers are used again. One that started later than the helper has only taken the number over.
              other.canPrecede(program) else { return Origin(kind: .system, name: "系統") }
        return found(from: other) ?? Origin(kind: .system, name: "系統")
    }

    /// The session or the app that the path of a program, or of one above it, names.
    private func found(from program: Program) -> Origin? {
        var app: String?
        for one in [program] + above(program, in: byID) {
            if one.isClaudeCode {
                let place = folder(one.id) ?? ""
                return Origin(kind: .session, name: place.isEmpty ? "?" : URL(filePath: place).lastPathComponent, place: place)
            }
            if let bundle = one.path.split(separator: "/").first(where: { $0.hasSuffix(".app") }) { app = String(bundle.dropLast(4)) }
        }
        return app.map { Origin(kind: .app, name: $0) }
    }
}

/// What each group has used between two lists of programs, the largest first. `busy` is what all cores together did in this
/// time: what no program of the user accounts for is work of the system, whose programs do not say how much they use.
/// `graphics` is the part of the graphics processor that each process has used.
public func usages(_ before: [Program], _ after: [Program], seconds: Double, busy: Double, graphics: [Int32: Double] = [:], folder: @escaping (Int32) -> String?) -> [Usage] {
    guard seconds > 0 else { return [] }
    let earlier = Dictionary(before.map { ($0.id, $0) }) { first, _ in first }
    let used = gains(from: earlier, to: after)
    // Asked once for each session and not for each of its programs.
    let folders = Dictionary(uniqueKeysWithValues: Set(after.filter(\.isClaudeCode).map(\.id)).compactMap { id in folder(id).map { (id, $0) } })
    let source = Origins(after) { folders[$0] }
    var groups: [Origins.Origin: Usage] = [.init(kind: .system, name: "系統"): Usage(kind: .system, name: "系統", cores: 0, memory: 0, programs: 0)]
    for program in after {
        let origin = source.origin(program)
        var group = groups[origin] ?? Usage(kind: origin.kind, name: origin.name, cores: 0, memory: 0, programs: 0, place: origin.place)
        group.cores += (used[program.id] ?? 0) / seconds
        group.memory += program.memory ?? 0
        // A GPU delta across two owners of a PID has no baseline for the new process.
        if let part = graphics[program.id], earlier[program.id]?.sameStart(as: program) ?? true {
            group.graphics += part
        }
        group.programs += 1
        groups[origin] = group
    }
    let known = groups.values.reduce(0) { $0 + $1.cores }
    groups[.init(kind: .system, name: "系統")]?.cores += max(busy - known, 0)

    func order(_ one: Usage, _ other: Usage) -> Bool { (other.cores, one.name) < (one.cores, other.name) }
    var sessions = groups.values.filter { $0.kind == .session }.sorted(by: order)
    let names = Dictionary(grouping: sessions, by: \.name).mapValues(\.count)
    for index in sessions.indices where names[sessions[index].name, default: 0] > 1 {
        let above = URL(filePath: sessions[index].place).deletingLastPathComponent().lastPathComponent
        sessions[index].name = "\(above)/\(sessions[index].name)"
    }
    var all = groups.values.filter { $0.kind != .session }
    if !sessions.isEmpty {
        all.append(Usage(kind: .claudeCode, name: "Claude Code", cores: sessions.reduce(0) { $0 + $1.cores },
                         memory: sessions.reduce(0) { $0 + $1.memory }, graphics: sessions.reduce(0) { $0 + $1.graphics }, programs: sessions.reduce(0) { $0 + $1.programs }, parts: sessions))
    }
    return all.sorted(by: order)
}

extension Program {
    /// Comes with macOS and is no app that a person opens, nor a command that a person runs, as those in `/usr/bin/` are.
    var isOfSystem: Bool {
        ["/System/", "/usr/libexec/", "/usr/sbin/", "/sbin/", "/Library/Apple/"].contains(where: path.hasPrefix) && !path.hasPrefix("/System/Applications/")
    }
}
