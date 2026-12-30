import Foundation

/// A program that may have been left behind: what had started it is gone, and it is still at work.
public struct Leftover: Equatable, Sendable, Identifiable {
    public var id: Int32
    public var started: UInt64
    public var name: String
    /// Seconds since it was started, and seconds of processor time, with those of the programs below it.
    public var age, used: Double
}

/// To have no parent is not enough, so all of these must hold:
/// - `launchd` does not run it, it does not come with macOS, and it is no extension of an app (these have a session of their own);
/// - the leader of its group is gone, or is this program: a command in a pipe has no parent either while its shell is still there;
/// - it runs for ten minutes, and has used a minute of processor time and a twentieth of a core on average. A tunnel or another
///   helper that somebody keeps on purpose uses next to nothing.
public func leftovers(_ programs: [Program], jobs: Set<Int32>) -> [Leftover] {
    let byID = Dictionary(programs.map { ($0.id, $0) }) { first, _ in first }
    let children = childrenByParent(programs, in: byID)
    return programs.compactMap { program in
        guard program.parent == 1, let age = program.age, age >= 600, !jobs.contains(program.id), program.session != program.id,
              program.group == program.id || byID[program.group] == nil, !program.isOfSystem, !program.isClaudeCode else { return nil }
        var used = 0.0, open = [program], seen: Set = [program.id]
        while let one = open.popLast() {
            used += (one.used ?? 0) + one.ended
            open += (children[one.id] ?? []).filter { seen.insert($0.id).inserted }
        }
        guard used >= 60, used / age >= 0.05 else { return nil }
        return Leftover(id: program.id, started: program.started, name: program.name, age: age, used: used)
    }.sorted { ($1.used, $0.id) < ($0.used, $1.id) }
}
