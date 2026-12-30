import Foundation

/// The seconds that each program has used between two lists of programs.
///
/// When a compiler ends, its time moves to the program that waited for it. So what that one gained by its children counts,
/// less what these had used before already. When nobody waited, as when a whole tree is ended, the time is gone, and only
/// that part is not seen; what the other programs used is known by themselves.
public func gains(_ before: [Program], _ after: [Program]) -> [Int32: Double] {
    gains(from: Dictionary(before.map { ($0.id, $0) }) { first, _ in first }, to: after)
}

/// Use the same index of the earlier sample for CPU and GPU accounting.
func gains(from earlier: [Int32: Program], to after: [Program]) -> [Int32: Double] {
    // Even a surviving number can have changed hands between samples.
    let there = Set(after.compactMap { one -> Int32? in
        guard let old = earlier[one.id], old.sameStart(as: one) else { return nil }
        return one.id
    })
    // By the nearest program above that is still there: what the ones that are gone had used.
    var known: [Int32: Double] = [:]
    for program in earlier.values where !there.contains(program.id) {
        if let heir = above(program, in: earlier).first(where: { there.contains($0.id) }) {
            known[heir.id, default: 0] += (program.used ?? 0) + program.ended
        }
    }
    return after.reduce(into: [:]) { gains, program in
        guard let used = program.used else { return }
        let past = there.contains(program.id) ? earlier[program.id] : nil
        gains[program.id] = max(used - (past?.used ?? 0), 0) + max(program.ended - (past?.ended ?? 0) - (known[program.id] ?? 0), 0)
    }
}

extension Program {
    /// A missing start time (zero) gives no evidence of reuse.
    func canPrecede(_ child: Program) -> Bool { child.started == 0 || started <= child.started }
    func sameStart(as other: Program) -> Bool { started == 0 || other.started == 0 || started == other.started }

    var isClaudeCode: Bool { path.contains("/claude/versions/") || path.hasSuffix("/claude") }
}

/// The parent of a program, its parent, and so on. A ring, which numbers used anew could make, ends.
func above(_ program: Program, in programs: [Int32: Program]) -> some Sequence<Program> {
    sequence(first: program) { child in
        guard child.parent > 1, let parent = programs[child.parent], parent.canPrecede(child) else { return nil }
        return parent
    }.prefix(64).dropFirst()
}

/// Downward walks must respect the same edges as `above`. Keep children of launchd even if PID 1 was not sampled.
func childrenByParent(_ programs: [Program], in byID: [Int32: Program]) -> [Int32: [Program]] {
    Dictionary(grouping: programs.filter { child in
        byID[child.parent]?.canPrecede(child) ?? true
    }, by: \.parent)
}
