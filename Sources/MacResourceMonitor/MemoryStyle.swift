import ResourceMonitorCore

/// How the memory is told, in the menu bar and at the top of the window.
enum MemoryStyle: String, CaseIterable {
    case left, held, percent

    /// The setting for it.
    static let key = "memoryStyle"

    var name: String {
        switch self {
        case .left: "剩下"
        case .held: "已用"
        case .percent: "百分比"
        }
    }

    /// For the menu bar, which has no room for a unit.
    func short(_ memory: Memory) -> String {
        switch self {
        case .left: Words.steadyGigabytes(memory.available)
        case .held: Words.steadyGigabytes(memory.held)
        case .percent: Words.percent(memory.held / memory.total)
        }
    }

    /// The widest that `short` can get.
    func widest(total: Double) -> String { self == .percent ? "100%" : Words.steadyGigabytes(total) }

    func text(_ memory: Memory) -> String {
        switch self {
        case .left: "剩 \(short(memory)) GB"
        case .held: "\(short(memory)) GB"
        case .percent: short(memory)
        }
    }

    /// What goes with it in small.
    func detail(_ memory: Memory) -> String {
        let total = Words.gigabytes(memory.total)
        return self == .percent ? "\(Words.gigabytes(memory.held)) / \(total) GB" : "共 \(total) GB"
    }
}
