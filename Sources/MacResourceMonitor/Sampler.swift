import Foundation
import ResourceMonitorCore

/// What the opened window shows.
struct Detail: Sendable {
    var usages: [Usage]
    var leftovers: [Leftover]
    var twice: [Residents.Finding]
    var memory: Memory
}

/// Reads the numbers away from the main thread, and remembers those of the time before, as only differences say something.
actor Sampler {
    private var total: (counters: Counters, time: Date)?
    private var detail: (programs: [Program], counters: Counters, time: Date)?
    private var minute: (programs: [Program], counters: Counters, time: Date)?
    private var servers: (findings: [Residents.Finding], jobs: Set<Int32>?, time: Date)?

    /// The part of all cores that was busy since the last call.
    func busyPart() -> Double? {
        guard let counters = Machine.counters() else { return nil }
        defer { total = (counters, Date()) }
        guard let total else { return nil }
        let ticks = counters.ticks(since: total.counters)
        return ticks.busy + ticks.idle > 0 ? ticks.busy / (ticks.busy + ticks.idle) : nil
    }

    func startDetail() { detail = nil }

    func readDetail() -> Detail? {
        guard let counters = Machine.counters(), let memory = Machine.memory() else { return nil }
        let programs = Machine.programs(), now = Date()
        defer { detail = (programs, counters, now) }
        // The first time it is compared with the last minute, so that the window is not empty.
        guard let before = detail ?? minute else { return nil }
        if servers.map({ now.timeIntervalSince($0.time) > 60 }) ?? true {
            servers = (Residents(programs) { Machine.arguments($0) }.findings, Machine.jobs(), now)
        }
        return Detail(usages: Self.usages(before, (programs, counters, now)),
                      // Without the list of `launchd` its services would look like leftovers.
                      leftovers: servers?.jobs.map { leftovers(programs, jobs: $0) } ?? [], twice: servers?.findings ?? [], memory: memory)
    }

    func readMinute() -> Minute? {
        guard let counters = Machine.counters(), let memory = Machine.memory() else { return nil }
        let programs = Machine.programs(), now = Date()
        defer { minute = (programs, counters, now) }
        // After a sleep of the Mac it would be no minute.
        guard let minute, now.timeIntervalSince(minute.time) < 180 else { return nil }
        let ticks = counters.ticks(since: minute.counters)
        return Minute(time: now, cores: Self.cores(ticks), held: memory.held, usages: Self.usages(minute, (programs, counters, now)))
    }

    private static func cores(_ ticks: (busy: Double, idle: Double)) -> Double {
        ticks.busy + ticks.idle > 0 ? ticks.busy / (ticks.busy + ticks.idle) * Double(Machine.cores) : 0
    }
    private static func usages(_ before: (programs: [Program], counters: Counters, time: Date), _ after: (programs: [Program], counters: Counters, time: Date)) -> [Usage] {
        ResourceMonitorCore.usages(before.programs, after.programs, seconds: after.time.timeIntervalSince(before.time),
                                   busy: cores(after.counters.ticks(since: before.counters))) { Machine.folder($0) }
    }
}

/// Looks for a program that uses up the memory. Apart from the other numbers, so that nothing there can hold it up.
actor MemoryWatch {
    struct Judged: Sendable {
        var verdict: MemoryGuard.Verdict
        var origin: String
        var paused: Bool
    }

    private var guardian = MemoryGuard()

    /// Looks for a program that uses up the memory, and pauses it when that is allowed.
    func watchMemory() -> [Judged] {
        guard let memory = Machine.memory(), guardian.needsPrograms(memory, now: Date()) else { return [] }
        let programs = Machine.programs()
        let verdicts = guardian.judge(programs, memory, now: Date())
        guard !verdicts.isEmpty else { return [] }
        // First the signal, and then the names: every second counts.
        let paused = verdicts.map { verdict in
            if case .runaway(let one) = verdict { one.canBePaused && Signals.pause(one.id, started: one.started) } else { false }
        }
        let origins = Origins(programs) { Machine.folder($0) }
        // What cannot be paused would be told of again every second.
        for (verdict, paused) in zip(verdicts, paused) where !paused {
            if case .runaway(let one) = verdict { guardian.allow(one.id, started: one.started) }
        }
        return zip(verdicts, paused).map { Judged(verdict: $0, origin: origins.origin($0.program).text, paused: $1) }
    }

    func allow(_ id: Int32, started: UInt64) { guardian.allow(id, started: started) }
}
