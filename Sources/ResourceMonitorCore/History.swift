import Foundation

/// What was used in one minute.
public struct Minute: Codable, Equatable, Sendable, Identifiable {
    public struct Part: Codable, Equatable, Sendable {
        public var name: String
        public var cores: Double
        public init(name: String, cores: Double) { (self.name, self.cores) = (name, cores) }
    }
    public var time: Date
    public var cores: Double
    /// Bytes held of all memory.
    public var held: Double
    /// How busy the graphics processor was, from 0 to 1. Nil when it is not known, as in the records of older versions.
    public var graphics: Double?
    /// The same two every half second, in percent, as they were read. The mean of a minute hides ten seconds at full load,
    /// and those are what the user feels. Nil in the records of older versions.
    public var processorPulse: Data?
    public var graphicsPulse: Data?
    /// Those that used the most.
    public var top: [Part]
    public var id: Date { time }

    public init(time: Date, cores: Double, held: Double, graphics: Double? = nil, processorPulse: Data? = nil, graphicsPulse: Data? = nil, usages: [Usage]) {
        (self.time, self.cores, self.held, self.graphics) = (time, cores, held, graphics)
        (self.processorPulse, self.graphicsPulse) = (processorPulse, graphicsPulse)
        let parts = usages.flatMap { group in
            group.kind == .claudeCode ? group.parts.map { Part(name: "Claude Code（\($0.name)）", cores: $0.cores) } : [Part(name: group.name, cores: group.cores)]
        }
        top = Array(parts.filter { $0.cores >= 0.05 }.sorted { $0.cores > $1.cores }.prefix(5))
    }
}

/// The minutes without the time that has no record, as when the Mac slept or this app did not run.
public func stretches(_ minutes: [Minute]) -> [[Minute]] {
    minutes.reduce(into: []) { all, one in
        if let last = all.last?.last, one.time.timeIntervalSince(last.time) <= 150 { all[all.count - 1].append(one) } else { all.append([one]) }
    }
}

/// The minute at that time, or nil when there is no record of it.
public func recorded(near time: Date, in minutes: [Minute]) -> Minute? {
    minutes.min { abs($0.time.timeIntervalSince(time)) < abs($1.time.timeIntervalSince(time)) }
        .flatMap { abs($0.time.timeIntervalSince(time)) <= 45 ? $0 : nil }
}

/// The minutes of the last hours, in a file that only the user can read: the names of folders are private. One line each,
/// so that a Mac that stops in the middle loses at most one.
public struct History: Sendable {
    /// What is older goes, the next time that a minute is added.
    public var kept: TimeInterval
    public private(set) var minutes: [Minute] = []
    private let file: URL
    private var lines = 0
    /// The first time, the file is written anew: a crash can have cut off its last line, and others could have been let read it.
    private var isChecked = false

    public init(_ file: URL, kept: TimeInterval = 6 * 3600, now: Date) {
        (self.file, self.kept) = (file, kept)
        let text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        let decoder = JSONDecoder()
        minutes = text.split(separator: "\n").compactMap { try? decoder.decode(Minute.self, from: Data($0.utf8)) }
            .filter { $0.time <= now && now.timeIntervalSince($0.time) <= kept }
        lines = text.split(separator: "\n").count
    }

    public mutating func add(_ minute: Minute) throws {
        minutes.append(minute)
        let kept = kept
        minutes.removeAll { minute.time.timeIntervalSince($0.time) > kept }
        let encoder = JSONEncoder(), line = try encoder.encode(minute) + Data("\n".utf8)
        // Once in a while the old ones are left out of the file too.
        if !isChecked || lines >= minutes.count + 60 || !FileManager.default.fileExists(atPath: file.path) {
            var all = Data()
            for one in minutes { all += try encoder.encode(one) + Data("\n".utf8) }
            try writePrivately(all, to: file)
            lines = minutes.count
            isChecked = true
        } else {
            let handle = try FileHandle(forWritingTo: file)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
            lines += 1
        }
    }
}

/// Only the user can read the file, and it is there as a whole or not at all.
public func writePrivately(_ data: Data, to file: URL) throws {
    let files = FileManager.default
    try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let new = file.deletingLastPathComponent().appending(path: ".\(file.lastPathComponent).new")
    try? files.removeItem(at: new)
    guard files.createFile(atPath: new.path, contents: data, attributes: [.posixPermissions: 0o600]) else { throw CocoaError(.fileWriteUnknown) }
    guard rename(new.path, file.path) == 0 else { throw CocoaError(.fileWriteUnknown) }
}
