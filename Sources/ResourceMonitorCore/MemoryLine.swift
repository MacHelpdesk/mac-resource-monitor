import Foundation
import StatSwiftNonparametricRegression

/// A point of the line of the memory.
public struct MemoryPoint: Equatable, Sendable, Identifiable {
    public var time: Date
    public var held: Double
    public var id: Date { time }
}

/// The memory held over time, a little smoothed, one line for each stretch that was recorded without a gap.
///
/// It is for the eye only. What a minute held is said as it was measured. The bandwidth is short, so that a program that
/// takes the memory within minutes is still seen as a step.
public func memoryLines(_ minutes: [Minute], bandwidth: TimeInterval = 120) -> [[MemoryPoint]] {
    stretches(minutes).map { stretch in
        let points = stretch.map { MemoryPoint(time: $0.time, held: $0.held) }
        // A line needs two points, and a record is of the minute before it.
        guard points.count > 1 else { return points.map { MemoryPoint(time: $0.time - 60, held: $0.held) } + points }
        let start = points[0].time, places = points.map { $0.time.timeIntervalSince(start) }
        guard let curve = try? KernelRegression(x: places, y: points.map(\.held)).fit(at: places, bandwidth: .fixed(bandwidth)) else { return points }
        return zip(points, curve).map { MemoryPoint(time: $0.time, held: $1.estimate) }
    }
}
