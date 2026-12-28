/// By what the groups are sorted.
public enum Order: String, Sendable {
    /// By the processor, the graphics processor or the memory, whichever the group uses the largest part of.
    case mixed
    case cores, graphics, memory

    /// A column that is chosen again gives the mixed order back.
    public func choosing(_ column: Order) -> Order { self == column ? .mixed : column }
}

/// The first groups in this order, and all others. `cores` and `memory` are those of the whole Mac.
///
/// The parts are compared and not added: a group that uses much of one alone can slow the Mac down.
public func ranked(_ usages: [Usage], by order: Order, cores: Double, memory: Double, limit: Int) -> (shown: [Usage], rest: [Usage]) {
    func part(_ one: Usage) -> Double {
        // Less than this is not worth a line.
        let ofCores = one.cores >= 0.05 ? one.cores / cores : 0, ofMemory = one.memory >= memory * 0.005 ? one.memory / memory : 0
        let ofGraphics = one.graphics >= 0.01 ? one.graphics : 0
        return switch order {
        case .mixed: max(ofCores, ofMemory, ofGraphics)
        case .cores: ofCores
        case .graphics: ofGraphics
        case .memory: ofMemory
        }
    }
    let sorted = usages.map { (usage: $0, part: part($0)) }.sorted { ($1.part, $0.usage.name) < ($0.part, $1.usage.name) }
    let count = min(sorted.prefix { $0.part > 0 }.count, limit)
    return (sorted.prefix(count).map(\.usage), sorted.dropFirst(count).map(\.usage))
}
