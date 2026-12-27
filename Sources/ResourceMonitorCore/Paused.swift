import Foundation

/// A program that was paused, until the user has decided. It is kept in a file, because it stays paused when this app ends.
public struct Paused: Codable, Equatable, Sendable, Identifiable {
    public var id: Int32
    public var started: UInt64
    public var name, origin: String
    public var memory: Double
    public var time: Date

    public init(_ program: Program, origin: String, time: Date) {
        (id, started, name, self.origin) = (program.id, program.started, program.name, origin)
        (memory, self.time) = (program.memory ?? 0, time)
    }

    public static func load(_ file: URL) -> [Paused] {
        (try? JSONDecoder().decode([Paused].self, from: Data(contentsOf: file))) ?? []
    }
    public static func save(_ all: [Paused], to file: URL) throws { try writePrivately(JSONEncoder().encode(all), to: file) }
}

/// Sends signals, and only to the program that was meant: a number of a process is used again for another one.
public enum Signals {
    public static func pause(_ id: Int32, started: UInt64) -> Bool { send(SIGSTOP, id, started) }
    public static func resume(_ id: Int32, started: UInt64) -> Bool { send(SIGCONT, id, started) }

    /// A paused program gets a request to end only when it runs again. So it has two seconds, and is then ended by force.
    public static func end(_ id: Int32, started: UInt64) async -> Bool {
        guard send(SIGTERM, id, started) else { return !Machine.same(id, started: started) }
        _ = send(SIGCONT, id, started)
        for _ in 0..<20 {
            try? await Task.sleep(for: .milliseconds(100))
            if !Machine.same(id, started: started) { return true }
        }
        _ = send(SIGKILL, id, started)
        try? await Task.sleep(for: .milliseconds(300))
        return !Machine.same(id, started: started)
    }

    private static func send(_ signal: Int32, _ id: Int32, _ started: UInt64) -> Bool {
        id > 1 && Machine.same(id, started: started) && kill(id, signal) == 0
    }
}
