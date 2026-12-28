import Foundation
import IOKit

/// What the graphics processor does. macOS keeps these numbers in its registry of devices, where they are not documented:
/// all of them can be missing.
public struct Graphics: Equatable, Sendable {
    /// Seconds of its time that each process has used since it was started.
    public var used: [Int32: Double]
    public init(used: [Int32: Double]) { self.used = used }

    /// The part of the time that each process has used it, between two reads. A process that closes one of its connections
    /// loses what was counted there.
    public func parts(since before: Graphics, seconds: Double) -> [Int32: Double] {
        guard seconds > 0 else { return [:] }
        return used.reduce(into: [:]) { parts, one in
            // Without a number from before, all that it ever used would count to this short time.
            guard let old = before.used[one.key], one.value > old else { return }
            parts[one.key] = min((one.value - old) / seconds, 1)
        }
    }
}

extension Machine {
    /// How much of its time the graphics processor is busy, from 0 to 1. Nil when the system does not say.
    public static func graphicsPart() -> Double? {
        accelerators { service in
            let numbers = property(service, "PerformanceStatistics") as? [String: Any]
            return (numbers?["Device Utilization %"] as? NSNumber).map { min(max($0.doubleValue / 100, 0), 1) }
        }.max()
    }

    /// Which process has used how much. Each has a connection, or some, below the device.
    public static func graphics() -> Graphics {
        var used: [Int32: Double] = [:]
        _ = accelerators { service -> Void? in
            var children: io_iterator_t = 0
            guard IORegistryEntryGetChildIterator(service, kIOServicePlane, &children) == KERN_SUCCESS else { return nil }
            defer { IOObjectRelease(children) }
            while case let child = IOIteratorNext(children), child != 0 {
                defer { IOObjectRelease(child) }
                guard let creator = property(child, "IOUserClientCreator") as? String, let id = process(creator),
                      let usage = property(child, "AppUsage") as? [[String: Any]] else { continue }
                used[id, default: 0] += usage.reduce(0) { $0 + (($1["accumulatedGPUTime"] as? NSNumber)?.doubleValue ?? 0) } / 1e9
            }
            return nil
        }
        return Graphics(used: used)
    }

    /// From "pid 429, WindowServer".
    static func process(_ creator: String) -> Int32? {
        guard creator.hasPrefix("pid ") else { return nil }
        return Int32(creator.dropFirst(4).prefix { $0.isNumber })
    }

    private static func accelerators<Value>(_ read: (io_service_t) -> Value?) -> [Value] {
        var services: io_iterator_t = 0, values: [Value] = []
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &services) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(services) }
        while case let service = IOIteratorNext(services), service != 0 {
            defer { IOObjectRelease(service) }
            if let value = read(service) { values.append(value) }
        }
        return values
    }

    private static func property(_ entry: io_registry_entry_t, _ name: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, name as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
