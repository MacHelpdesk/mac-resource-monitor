import Foundation
import ResourceMonitorCore

/// What the opened window shows.
struct Detail: Sendable {
    var usages: [Usage]
    var leftovers: [Leftover]
    var twice: [Residents.Finding]
    var memory: Memory
}

/// What was read at one time.
private struct Reading: Sendable {
    var programs: [Program]
    var counters: Counters
    var graphics: Graphics
    var time: Date
}

/// Reads the numbers away from the main thread, and remembers those of the time before, as only differences say something.
actor Sampler {
    private var total: (counters: Counters, time: Date)?
    private var detail: Reading?
    private var minute: Reading?
    let pulse = Pulse()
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
        let programs = Machine.programs(), now = Reading(programs: programs, counters: counters, graphics: Machine.graphics(), time: Date())
        defer { detail = now }
        // The first time it is compared with the last minute, so that the window is not empty.
        guard let before = detail ?? minute else { return nil }
        if servers.map({ now.time.timeIntervalSince($0.time) > 60 }) ?? true {
            servers = (Residents(programs) { Machine.arguments($0) }.findings, Machine.jobs(), now.time)
        }
        return Detail(usages: Self.usages(before, now),
                      // Without the list of `launchd` its services would look like leftovers.
                      leftovers: servers?.jobs.map { leftovers(programs, jobs: $0) } ?? [], twice: (servers?.findings ?? []).map { $0.measured(programs, before: before.programs, seconds: now.time.timeIntervalSince(before.time)) },
                      memory: memory)
    }

    func readMinute() async -> Minute? {
        let beats = await pulse.take()
        guard let counters = Machine.counters(), let memory = Machine.memory() else { return nil }
        let now = Reading(programs: Machine.programs(), counters: counters, graphics: Machine.graphics(), time: Date())
        defer { minute = now }
        // After a sleep of the Mac it would be no minute.
        guard let minute, now.time.timeIntervalSince(minute.time) < 180 else { return nil }
        let ticks = counters.ticks(since: minute.counters)
        // After a short sleep it is not known which part of the time the beats are from.
        let isWhole = now.time.timeIntervalSince(minute.time) < 90
        return Minute(time: now.time, cores: Self.cores(ticks), held: memory.held,
                      graphics: beats.graphics.isEmpty ? nil : beats.graphics.reduce(0) { $0 + Double($1) } / Double(beats.graphics.count) / 100,
                      processorPulse: isWhole && !beats.processor.isEmpty ? beats.processor : nil,
                      graphicsPulse: isWhole && !beats.graphics.isEmpty ? beats.graphics : nil, usages: Self.usages(minute, now))
    }

    private static func cores(_ ticks: (busy: Double, idle: Double)) -> Double {
        ticks.busy + ticks.idle > 0 ? ticks.busy / (ticks.busy + ticks.idle) * Double(Machine.cores) : 0
    }
    private static func usages(_ before: Reading, _ after: Reading) -> [Usage] {
        let seconds = after.time.timeIntervalSince(before.time)
        return ResourceMonitorCore.usages(before.programs, after.programs, seconds: seconds, busy: cores(after.counters.ticks(since: before.counters)),
                                          graphics: after.graphics.parts(since: before.graphics, seconds: seconds), responsible: Machine.responsible) { Machine.folder($0) }
    }
}

/// Looks for a program or a job that uses up the memory. Apart from the other numbers, so that nothing there can hold it up.
actor MemoryWatch {
    struct Judged: Sendable {
        var verdict: MemoryGuard.Verdict
        var origin: String
        /// Those that were paused.
        var paused: [Program]
        /// Those that hold the most, when nobody in particular takes it.
        var largest: [(name: String, memory: Double)] = []
        var left = 0.0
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
            switch verdict {
            case .runaway(let one): one.canBePaused && Signals.pause(one.id, started: one.started) ? [one] : []
            case .together(let job): job.members.filter { Signals.pause($0.id, started: $0.started) }
            case .large, .short: [Program]()
            }
        }
        let origins = Origins(programs, responsible: Machine.responsible) { Machine.folder($0) }
        // What cannot be paused would be told of again every second.
        for (verdict, paused) in zip(verdicts, paused) {
            switch verdict {
            case .runaway(let one) where paused.isEmpty: guardian.allow(one.id, started: one.started)
            case .together(let job):
                for one in job.members where !paused.contains(one) { guardian.allow(one.id, started: one.started) }
            default: break
            }
        }
        return zip(verdicts, paused).map { verdict, paused in
            switch verdict {
            case .runaway(let one), .large(let one): return Judged(verdict: verdict, origin: origins.origin(one).text, paused: paused)
            case .together(let job): return Judged(verdict: verdict, origin: origins.origin(job.root).text, paused: paused)
            case .short: return Judged(verdict: verdict, origin: "", paused: [], largest: largest(programs, origins), left: memory.available)
            }
        }
    }

    private func largest(_ programs: [Program], _ origins: Origins) -> [(name: String, memory: Double)] {
        let sums = programs.reduce(into: [String: Double]()) { $0[origins.origin($1).text, default: 0] += $1.memory ?? 0 }
        return sums.sorted { $0.value > $1.value }.prefix(3).map { ($0.key, $0.value) }
    }

    /// The user lets these run on.
    func allow(_ question: Question) {
        for one in question.members { guardian.allow(one.id, started: one.started) }
        if let one = question.members.first, let job = one.job, let started = one.jobStarted { guardian.allowJob(job, started: started) }
    }
}
