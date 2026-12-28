import Foundation
import StatSwiftNonparametricRegression

/// A point of a line in the chart.
public struct LinePoint: Equatable, Sendable, Identifiable {
    public var time: Date
    public var value: Double
    public var id: Date { time }
}

/// A number of the minutes over time, a little smoothed, one line for each stretch that was recorded without a gap. A minute
/// that does not have the number is a gap too.
///
/// It is for the eye only. What a minute had is said as it was measured. The bandwidth is short, so that a program that
/// takes the memory within minutes is still seen as a step.
public func smoothLines(_ minutes: [Minute], bandwidth: TimeInterval = 120, of value: (Minute) -> Double?) -> [[LinePoint]] {
    stretches(minutes.filter { value($0) != nil }).map { stretch in
        let points = stretch.compactMap { minute in value(minute).map { LinePoint(time: minute.time, value: $0) } }
        // A line needs two points, and a record is of the minute before it.
        guard points.count > 1 else { return points.map { LinePoint(time: $0.time - 60, value: $0.value) } + points }
        let start = points[0].time, places = points.map { $0.time.timeIntervalSince(start) }
        guard let curve = try? KernelRegression(x: places, y: points.map(\.value)).fit(at: places, bandwidth: .fixed(bandwidth)) else { return points }
        return zip(points, curve).map { LinePoint(time: $0.time, value: $1.estimate) }
    }
}
