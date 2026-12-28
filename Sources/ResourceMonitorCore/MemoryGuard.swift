import Foundation

/// A program and those that it started, and that take more memory now.
public struct Job: Equatable, Sendable {
    public var root: Program
    /// Those that take more, the largest first. The others can go on.
    public var members: [Program]
    public var memory: Double { members.reduce(0) { $0 + ($1.memory ?? 0) } }
}

/// Finds the program that is about to use up the memory, or the job. It only decides; it stops nothing.
///
/// Give it the memory of the Mac every second. A list of all programs costs much more, so it says when it needs one.
public struct MemoryGuard: Sendable {
    public enum Verdict: Equatable, Sendable {
        /// It takes more memory quickly, and there will soon be none left.
        case runaway(Program)
        /// It holds a large part of the memory, and little is left.
        case large(Program)
        /// Several programs of one job do that together.
        case together(Job)
        /// Hardly any is left, and nobody in particular takes it.
        case short
    }
    /// Growth counts from this many bytes on, within `window` seconds.
    static let growth = 1_073_741_824.0, window = 10.0
    /// A program that holds less than this part of all memory is never named.
    static let share = 0.1
    /// Of a job, those that took so many bytes more.
    static let part = 33_554_432.0

    private struct Key: Hashable { var id: Int32, started: UInt64 }
    private var sizes: [(time: Date, of: [Key: Double], available: Double)] = []
    private var last: (time: Date, available: Double)?
    private var listed: Date?
    /// These were told already, or the user lets them run on.
    private var told: Set<Key> = [], allowed: Set<Key> = [], allowedJobs: Set<Key> = []
    private var toldShort = false
    /// Those that were named to be paused.
    private var named: Set<Key> = []

    public init() {}

    public mutating func needsPrograms(_ memory: Memory, now: Date) -> Bool {
        defer { last = (now, memory.available) }
        guard let listed, let last else { return true }
        let since = now.timeIntervalSince(listed)
        // 0.5% of all memory in a second: 640 MB of 128 GB.
        return since >= 10 || last.available - memory.available >= memory.total * 0.005 || (memory.available < memory.total * 0.15 && since >= 2)
    }

    public mutating func judge(_ programs: [Program], _ memory: Memory, now: Date) -> [Verdict] {
        listed = now
        var sizeNow: [Key: Double] = [:]
        for one in programs { sizeNow[Key(id: one.id, started: one.started)] = one.memory }
        sizes.removeAll { now.timeIntervalSince($0.time) > Self.window || $0.time >= now }
        let earlier = sizes
        sizes.append((now, sizeNow, memory.available))
        // By what still runs and not by its size: an answer of the user holds until the program ends.
        let there = Set(programs.map { Key(id: $0.id, started: $0.started) })
        told.formIntersection(there)
        allowed.formIntersection(there)
        allowedJobs.formIntersection(there)
        named.formIntersection(there)
        if memory.available > memory.total * 0.3 { told = [] }
        if memory.available > memory.total * 0.2 { toldShort = false }
        let byID = Dictionary(programs.map { ($0.id, $0) }) { first, _ in first }
        func isAllowed(_ program: Program) -> Bool {
            allowed.contains(Key(id: program.id, started: program.started))
                || (!allowedJobs.isEmpty && ([program] + above(program, in: byID)).contains { allowedJobs.contains(Key(id: $0.id, started: $0.started)) })
        }
        /// What it took since that list. Nil when that is not known.
        func gained(_ program: Program, since past: (time: Date, of: [Key: Double], available: Double)) -> Double? {
            guard let size = program.memory else { return nil }
            // A program that is not in an earlier list held nothing only when it was started since. Else it could not be
            // read, and the next list tells.
            let isNew = (program.age ?? .infinity) < now.timeIntervalSince(past.time)
            return (past.of[Key(id: program.id, started: program.started)] ?? (isNew ? 0 : nil)).map { size - $0 }
        }

        var found: [Verdict] = []
        for program in programs.sorted(by: { ($0.memory ?? 0) > ($1.memory ?? 0) }) {
            guard let size = program.memory, size >= memory.total * Self.share else { break }
            let key = Key(id: program.id, started: program.started)
            guard !program.stopped, !isAllowed(program) else { continue }
            var rate = 0.0
            for past in earlier {
                guard let gained = gained(program, since: past), gained >= Self.growth else { continue }
                rate = max(rate, gained / now.timeIntervalSince(past.time))
            }
            if rate > 0, memory.available <= Self.floor(memory, rate: rate) {
                named.insert(key)
                found.append(.runaway(program))
            } else if rate == 0, size >= memory.total * 0.25, memory.available < memory.total * 0.2, told.insert(key).inserted {
                found.append(.large(program))
            }
        }
        let isRunaway = found.contains { if case .runaway = $0 { true } else { false } }
        guard !isRunaway, memory.available <= memory.total * 0.2 else { return found }

        let running = programs.filter { !$0.stopped && !isAllowed($0) }
        for past in earlier {
            let gains = running.compactMap { one in gained(one, since: past).flatMap { $0 >= Self.part ? (one, $0) : nil } }
            let jobs = Self.jobs(gains, byID, large: memory.total * Self.share).filter { _, gain in
                // Programs that end while others start look like growth. Then as much is left as before.
                past.available - memory.available >= gain / 2 && memory.available <= Self.floor(memory, rate: gain / now.timeIntervalSince(past.time))
            }.map(\.0)
            guard !jobs.isEmpty else { continue }
            let members = Set(jobs.flatMap(\.members).map { Key(id: $0.id, started: $0.started) })
            named.formUnion(members)
            // Not also that it goes on.
            return found.filter { if case .large(let one) = $0 { !members.contains(Key(id: one.id, started: one.started)) } else { true } } + jobs.map { .together($0) }
        }
        // What was paused holds its memory until the user decides, and was told of.
        let waits = programs.contains { $0.stopped && named.contains(Key(id: $0.id, started: $0.started)) }
        if memory.available <= memory.total * 0.1, !waits, !toldShort {
            toldShort = true
            found.append(.short)
        }
        return found
    }

    /// What is left would last for four seconds. A fast start of something large must not be stopped while much is left.
    private static func floor(_ memory: Memory, rate: Double) -> Double { max(memory.total * 0.1, min(rate * 4, memory.total * 0.2)) }

    /// The jobs that took more than `growth` and hold more than `large`, with what they took.
    ///
    /// A job is the lowest program with nearly all of the growth below it, or in it. Each command of a session of Claude Code is a job of its
    /// own, so that nobody has to end one to be rid of the other.
    private static func jobs(_ gains: [(program: Program, gained: Double)], _ byID: [Int32: Program], large: Double) -> [(Job, Double)] {
        /// The program, and those above it up to the command of the session.
        func line(_ program: Program) -> [Program] {
            [program] + above(program, in: byID).prefix { !$0.isClaudeCode }
        }
        // The session itself goes on, or it could not say what happened.
        let gains = gains.filter { !$0.program.isClaudeCode && $0.program.canBePaused }.map { (program: $0.program, gained: $0.gained, line: line($0.program)) }
        return Dictionary(grouping: gains) { $0.line.last!.id }.values.compactMap { gains in
            var sums: [Int32: (gained: Double, held: Double, depth: Int)] = [:]
            for one in gains {
                for (index, program) in one.line.enumerated() {
                    let sum = sums[program.id] ?? (0, 0, one.line.count - index)
                    sums[program.id] = (sum.gained + one.gained, sum.held + (one.program.memory ?? 0), sum.depth)
                }
            }
            let all = gains.reduce(0) { $0 + $1.gained }
            let fitting = sums.filter { $0.value.gained >= max(all * 0.8, growth) && $0.value.held >= large }
            guard let root = fitting.max(by: { $0.value.depth < $1.value.depth }), let program = byID[root.key] else { return nil }
            let members = gains.filter { $0.line.contains { $0.id == root.key } }.map(\.program).sorted { ($0.memory ?? 0) > ($1.memory ?? 0) }
            return (Job(root: program, members: members), root.value.gained)
        }.sorted { $0.1 > $1.1 }
    }

    /// The user lets this program run on. It is left alone until it ends.
    public mutating func allow(_ id: Int32, started: UInt64) { allowed.insert(Key(id: id, started: started)) }
    /// Also what this one starts later.
    public mutating func allowJob(_ id: Int32, started: UInt64) { allowedJobs.insert(Key(id: id, started: started)) }
}

extension Program {
    /// Without these the Mac does not react any more, or nobody could be asked. They are only told of.
    private static let needed: Set = [
        "launchd", "kernel_task", "WindowServer", "loginwindow", "logind", "Dock", "Finder", "SystemUIServer", "ControlCenter",
        "NotificationCenter", "usernoted", "UserNotificationCenter", "Spotlight", "MacResourceMonitor",
    ]
    /// Whether it can be paused. Programs of macOS are not, as other programs wait for them; a page of Safari is.
    public var canBePaused: Bool {
        used != nil && !stopped && id != getpid() && !Self.needed.contains(name) && (!isOfSystem || name.hasPrefix("com.apple.WebKit.WebContent"))
    }
    /// Whether the user can be offered to end it. macOS starts its own services anew.
    public var canBeEnded: Bool { used != nil && id != getpid() && !Self.needed.contains(name) }
}
