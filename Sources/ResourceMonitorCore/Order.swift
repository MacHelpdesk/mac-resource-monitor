/// By what the groups are sorted.
public enum Order: String, Sendable {
    /// By the processor, the graphics processor or the memory, whichever the group uses the largest part of.
    case mixed
    case cores, graphics, memory

    /// A column that is chosen again gives the mixed order back.
    public func choosing(_ column: Order) -> Order { self == column ? .mixed : column }
}

extension Usage {
    fileprivate var listedCores: Double { cores >= 0.05 ? cores : 0 }
    fileprivate var listedGraphics: Double { graphics >= 0.01 ? graphics : 0 }
    fileprivate func listedMemory(_ total: Double) -> Double { memory >= total * 0.005 ? memory : 0 }

    /// The terminal has room for every qualifying group, and always shows Claude Code and its sessions.
    public func isPrintable(memory total: Double) -> Bool {
        kind == .claudeCode || listedCores > 0 || listedGraphics > 0 || listedMemory(total) > 0
    }
}

/// The first groups in this order, and all others. The expanded list compares actual shares, including those
/// below the main list's thresholds. Ties in the chosen column show the most active groups first.
public func ranked(_ usages: [Usage], by order: Order, cores: Double, memory: Double, limit: Int,
                   includingSmall: Bool = false) -> (shown: [Usage], rest: [Usage]) {
    let sorted = usages.map { one in
        let cpu = (includingSmall ? one.cores : one.listedCores) / cores
        let ram = (includingSmall ? one.memory : one.listedMemory(memory)) / memory
        let gpu = includingSmall ? one.graphics : one.listedGraphics
        let largest = max(cpu, ram, gpu)
        let part = switch order {
        case .mixed: largest
        case .cores: cpu
        case .graphics: gpu
        case .memory: ram
        }
        return (usage: one, part: part, tie: includingSmall ? largest : 0)
    }.sorted { a, b in
        if a.part != b.part { return a.part > b.part }
        if a.tie != b.tie { return a.tie > b.tie }
        if a.usage.name != b.usage.name { return a.usage.name < b.usage.name }
        return a.usage.id < b.usage.id
    }
    let eligible = includingSmall ? sorted.count : sorted.prefix { $0.part > 0 }.count
    let count = min(eligible, max(0, limit))
    return (sorted.prefix(count).map(\.usage), sorted.dropFirst(count).map(\.usage))
}
