import Darwin
import Foundation

/// The ticks that all cores together have spent since the Mac was started, as the system counts them. The numbers wrap
/// after some weeks, so only the difference of two reads says something.
public struct Counters: Equatable, Sendable {
    public var user, system, nice, idle: UInt32

    public func ticks(since before: Counters) -> (busy: Double, idle: Double) {
        (Double(user &- before.user) + Double(system &- before.system) + Double(nice &- before.nice), Double(idle &- before.idle))
    }
}

/// A program that runs.
public struct Program: Equatable, Sendable {
    public var id, parent: Int32
    public var path: String
    /// Seconds of processor time. Nil when the system does not say, as for the programs of another user.
    public var used: Double?
    /// Those of its children that have ended, and that it has waited for.
    public var ended = 0.0
    /// Bytes that are its own: what programs share counts to none of them. Nil when the system does not say, as above.
    public var memory: Double?
    /// Seconds since it was started, without those the Mac slept.
    public var age: Double?
    /// When it was started, as the system counts, and 0 when that cannot be read. With the number of the process it tells one
    /// program from a later one.
    public var started: UInt64 = 0
    public var group: Int32 = 0
    /// Apps' extensions and services have one of their own.
    public var session: Int32 = 0
    public var stopped = false
    /// The program that it works for, as macOS sees it: for a page of Safari that is Safari. Nil when macOS does not say.
    public var responsible: Int32?

    public init(id: Int32, parent: Int32, path: String, used: Double? = nil, ended: Double = 0, memory: Double? = nil, age: Double? = nil,
                started: UInt64 = 0, group: Int32 = 0, session: Int32 = 0, stopped: Bool = false, responsible: Int32? = nil) {
        (self.id, self.parent, self.path, self.used, self.ended) = (id, parent, path, used, ended)
        (self.memory, self.age, self.started, self.group, self.session, self.stopped) = (memory, age, started, group, session, stopped)
        self.responsible = responsible
    }

    public var name: String { path.split(separator: "/").last.map(String.init) ?? "程序 \(id)" }
}

/// The memory of the whole Mac, in bytes.
public struct Memory: Equatable, Sendable {
    public var total: Double
    /// What apps, the system and compressed pages hold. The rest is free, or a copy of files that can be dropped at once.
    public var held: Double
    public var available: Double { max(total - held, 0) }

    public init(total: Double, held: Double) { (self.total, self.held) = (total, held) }
}

/// What is read from this Mac.
public enum Machine {
    public static let cores = ProcessInfo.processInfo.processorCount
    private static let host = mach_host_self()

    /// Not `host_statistics`: that hands out old numbers when anybody on the Mac has asked it a few times in a second.
    public static func counters() -> Counters? {
        var cores: natural_t = 0, count: mach_msg_type_number_t = 0
        var info: processor_info_array_t?
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &cores, &info, &count) == KERN_SUCCESS, let info else { return nil }
        defer { vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(count) * MemoryLayout<integer_t>.stride)) }
        func sum(_ state: Int32) -> UInt32 {
            stride(from: Int(state), to: Int(count), by: Int(CPU_STATE_MAX)).reduce(0) { $0 &+ UInt32(bitPattern: info[$1]) }
        }
        return Counters(user: sum(CPU_STATE_USER), system: sum(CPU_STATE_SYSTEM), nice: sum(CPU_STATE_NICE), idle: sum(CPU_STATE_IDLE))
    }

    private static let secondsPerTick: Double = {
        var base = mach_timebase_info_data_t()
        mach_timebase_info(&base)
        return Double(base.numer) / Double(base.denom) / 1_000_000_000
    }()

    public static func programs() -> [Program] { programs { responsible($0) } }

    static func programs(responsible: (Int32) -> Int32?) -> [Program] {
        // Some may be started between the two calls.
        var ids = [pid_t](repeating: 0, count: Int(max(proc_listallpids(nil, 0), 0)) + 256)
        let count = proc_listallpids(&ids, Int32(ids.count * MemoryLayout<pid_t>.size))
        var buffer = [UInt8](repeating: 0, count: 4096)
        return ids.prefix(Int(max(count, 0))).compactMap { id in
            var info = proc_bsdshortinfo()
            let size = Int32(MemoryLayout<proc_bsdshortinfo>.size)
            guard proc_pidinfo(id, PROC_PIDT_SHORTBSDINFO, 0, &info, size) == size else { return nil }
            var usage = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &usage) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(id, RUSAGE_INFO_V4, $0) }
            }
            let length = proc_pidpath(id, &buffer, UInt32(buffer.count))
            let now = mach_absolute_time()
            return Program(id: id, parent: pid_t(info.pbsi_ppid), path: String(decoding: buffer.prefix(Int(max(length, 0))), as: UTF8.self),
                           used: status == 0 ? Double(usage.ri_user_time + usage.ri_system_time) * secondsPerTick : nil,
                           ended: status == 0 ? Double(usage.ri_child_user_time + usage.ri_child_system_time) * secondsPerTick : 0,
                           memory: status == 0 ? Double(usage.ri_phys_footprint) : nil,
                           age: status == 0 ? Double(now - min(usage.ri_proc_start_abstime, now)) * secondsPerTick : nil,
                           started: usage.ri_proc_start_abstime, group: pid_t(info.pbsi_pgid), session: getsid(id),
                           stopped: info.pbsi_status == UInt32(SSTOP), responsible: responsible(id))
        }
    }

    /// The system hands out the count, the path, zeros up to the next multiple of 8, the arguments, and then the environment,
    /// which must not be taken for arguments. More zeros mean that the first argument is empty: then nothing is said.
    public static func arguments(_ id: Int32) -> [String]? {
        var name = [CTL_KERN, KERN_PROCARGS2, id], size = 0
        guard id > 0, sysctl(&name, 3, nil, &size, nil, 0) == 0, size > 4 else { return nil }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&name, 3, &bytes, &size, nil, 0) == 0, size > 4 else { return nil }
        let count = bytes.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        let rest = bytes[4..<size]
        guard count > 0, let end = rest.firstIndex(of: 0), let start = rest[end...].firstIndex(where: { $0 != 0 }),
              start == 4 + (end - 4 + 8) / 8 * 8 else { return nil }
        let parts = rest[start...].split(separator: 0, maxSplits: Int(count), omittingEmptySubsequences: false).prefix(Int(count))
        return parts.map { String(decoding: $0, as: UTF8.self) }
    }

    public static func memory() -> Memory? {
        var pages = vm_statistics64(), count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &pages) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(host, HOST_VM_INFO64, $0, &count) }
        }
        guard status == KERN_SUCCESS else { return nil }
        let held = Double(pages.internal_page_count) - Double(pages.purgeable_count) + Double(pages.wire_count) + Double(pages.compressor_page_count)
        return Memory(total: Double(ProcessInfo.processInfo.physicalMemory), held: held * Double(getpagesize()))
    }

    /// The folder in which a program works.
    public static func folder(_ id: Int32) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(id, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = withUnsafeBytes(of: &info.pvi_cdir.vip_path) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return path.isEmpty ? nil : path
    }

    /// The program for which another one works. No header names the function that knows it, so it is looked up, and without
    /// it nobody is named.
    static func responsible(_ id: Int32, ask: ((pid_t) -> pid_t)? = responsibleFor) -> Int32? {
        guard let answer = ask?(id), answer > 0 else { return nil }
        return answer
    }
    static let responsibleFor: (@convention(c) (pid_t) -> pid_t)? = {
        // The number of `RTLD_DEFAULT`, which Swift does not know: look in all that is loaded.
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid").map { unsafeBitCast($0, to: (@convention(c) (pid_t) -> pid_t).self) }
    }()

    /// What `launchd` runs for this user: these have no parent although nobody left them behind. Nil when it cannot be asked.
    public static func jobs() -> Set<Int32>? {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: "/bin/launchctl")
        process.arguments = ["list"]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil, let data = try? pipe.fileHandleForReading.readToEnd() else { return nil }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return nil }
        return Set(String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap { $0.split(separator: "\t").first.flatMap { Int32($0) } })
    }

    /// The program with this number as it is now, when it is still the same one.
    public static func same(_ id: Int32, started: UInt64) -> Bool {
        var usage = rusage_info_v4()
        let status = withUnsafeMutablePointer(to: &usage) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(id, RUSAGE_INFO_V4, $0) }
        }
        return status == 0 && usage.ri_proc_start_abstime == started
    }
}
