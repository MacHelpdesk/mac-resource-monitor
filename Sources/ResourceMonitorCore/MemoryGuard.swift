import Foundation

/// Finds the program that is about to use up the memory. It only decides; it stops nothing.
///
/// Give it the memory of the Mac every second. A list of all programs costs much more, so it says when it needs one.
public struct MemoryGuard: Sendable {
    public enum Verdict: Equatable, Sendable {
        /// It takes more memory quickly, and there will soon be none left.
        case runaway(Program)
        /// It holds a large part of the memory, and little is left.
        case large(Program)

        public var program: Program {
            switch self { case .runaway(let one), .large(let one): one }
        }
    }
    /// Growth counts from this many bytes on, within `window` seconds.
    static let growth = 1_073_741_824.0, window = 10.0
    /// A program that holds less than this part of all memory is never named.
    static let share = 0.1

    private struct Key: Hashable { var id: Int32, started: UInt64 }
    private var sizes: [(time: Date, of: [Key: Double])] = []
    private var last: (time: Date, available: Double)?
    private var listed: Date?
    /// These were told already, or the user lets them run on.
    private var told: Set<Key> = [], allowed: Set<Key> = []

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
        for one in programs {
            if let size = one.memory, size >= Self.growth / 4 { sizeNow[Key(id: one.id, started: one.started)] = size }
        }
        sizes.removeAll { now.timeIntervalSince($0.time) > Self.window || $0.time >= now }
        let earlier = sizes
        sizes.append((now, sizeNow))
        // By what still runs and not by its size: an answer of the user holds until the program ends.
        let there = Set(programs.map { Key(id: $0.id, started: $0.started) })
        told.formIntersection(there)
        allowed.formIntersection(there)
        if memory.available > memory.total * 0.3 { told = [] }

        var found: [Verdict] = []
        for program in programs.sorted(by: { ($0.memory ?? 0) > ($1.memory ?? 0) }) {
            guard let size = program.memory, size >= memory.total * Self.share else { break }
            let key = Key(id: program.id, started: program.started)
            guard !program.stopped, !allowed.contains(key) else { continue }
            var rate = 0.0
            for past in earlier {
                let seconds = now.timeIntervalSince(past.time)
                // A program that is not in an earlier list held nothing only when it was started since. Else it was small or
                // could not be read, and the next list tells.
                guard let size0 = past.of[key] ?? ((program.age ?? .infinity) < seconds ? 0 : nil) else { continue }
                let gained = size - size0
                if gained >= Self.growth { rate = max(rate, gained / seconds) }
            }
            // What is left would last for four seconds. A fast start of something large must not be stopped while much is left.
            let floor = max(memory.total * 0.1, min(rate * 4, memory.total * 0.2))
            if rate > 0, memory.available <= floor {
                found.append(.runaway(program))
            } else if rate == 0, size >= memory.total * 0.25, memory.available < memory.total * 0.2, told.insert(key).inserted {
                found.append(.large(program))
            }
        }
        return found
    }

    /// The user lets this program run on. It is left alone until it ends.
    public mutating func allow(_ id: Int32, started: UInt64) { allowed.insert(Key(id: id, started: started)) }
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
