import Accelerate
import Foundation

/// Reads how busy the processors are every half second. Apart from the other numbers: a long list of programs must not hold
/// it up, as that is when it matters.
public actor Pulse {
    public static let seconds = 0.5
    private var last: Counters?
    private var processor = Data()
    private var graphics = Data()

    public init() {}

    public func beat() {
        if let part = Machine.graphicsPart() { graphics.append(percent(part)) }
        guard let now = Machine.counters() else { return }
        defer { last = now }
        guard let last else { return }
        let ticks = now.ticks(since: last)
        if ticks.busy + ticks.idle > 0 { processor.append(percent(ticks.busy / (ticks.busy + ticks.idle))) }
    }

    /// Those since the last call.
    public func take() -> (processor: Data, graphics: Data) {
        defer { (processor, graphics) = (Data(), Data()) }
        return (processor, graphics)
    }

    private func percent(_ part: Double) -> UInt8 { UInt8((min(max(part, 0), 1) * 100).rounded()) }
}

/// The smoothing by a Gaussian kernel is one matrix times the beats. As these are half a second apart, each row of it holds
/// the same weights, only further to the right. So this one row is all of it.
private struct Weights {
    /// To each side. Further away the weights are below 0.0004.
    let reach: Int
    let row: [Double]
    /// The chart gets one point for this many beats.
    static let step = 10

    init(bandwidth: Double) {
        let reach = Int(4 * bandwidth / Pulse.seconds)
        self.reach = reach
        row = (-reach...reach).map { exp(-pow(Double($0) * Pulse.seconds / bandwidth, 2) / 2) }
    }

    /// The rows for each `step`th beat, up to the last one, times the beats.
    func times(_ beats: [Double]) -> [Double] {
        let step = Self.step, count = (beats.count - 1) / step + 1, first = (beats.count - 1) % step
        // The middle of the first row is at beat `first`.
        let before = [Double](repeating: 0, count: reach - first), after = [Double](repeating: 0, count: reach)
        func product(_ values: [Double]) -> [Double] {
            var result = [Double](repeating: 0, count: count)
            vDSP_desampD(before + values + after, step, row, &result, vDSP_Length(count), vDSP_Length(row.count))
            return result
        }
        // Next to an end a part of the weights has no beat.
        return vDSP.divide(product(beats), product([Double](repeating: 1, count: beats.count)))
    }
}

/// The parts from 0 to 1 over time, smoothed from what was read every half second. One line for each stretch without a gap.
/// Minutes of an older version have only their means, with a straight line from one to the next.
public func pulseLines(_ minutes: [Minute], bandwidth: TimeInterval, pulse: (Minute) -> Data?, mean: (Minute) -> Double?) -> [[LinePoint]] {
    let weights = Weights(bandwidth: bandwidth)
    let lines = stretches(minutes.filter { mean($0) != nil }).map { stretch in
        var beats: [Double] = [], before: Date?, last: Double?
        for minute in stretch {
            let read = [UInt8](pulse(minute) ?? Data())
            let length = before.map { minute.time.timeIntervalSince($0) } ?? (read.isEmpty ? 60 : Double(read.count) * Pulse.seconds)
            // A little less than two a second are read. They are spread evenly over the minute.
            let count = max(Int((length / Pulse.seconds).rounded()), 1)
            let value = mean(minute) ?? 0, from = last ?? value
            beats += read.isEmpty ? (1...count).map { from + (value - from) * Double($0) / Double(count) } : (0..<count).map { Double(read[$0 * read.count / count]) / 100 }
            (before, last) = (minute.time, read.isEmpty ? value : nil)
        }
        let end = stretch[stretch.count - 1].time, line = weights.times(beats)
        return line.enumerated().map { LinePoint(time: end - Double((line.count - 1 - $0) * Weights.step) * Pulse.seconds, value: $1) }
    }
    // Many hours have more points than the chart has room for. The highs and lows of a few points are kept: to leave out
    // every other point would lose the peaks.
    let most = 4_320, count = lines.reduce(0) { $0 + $1.count }, group = count > most ? (2 * count + most - 1) / most : 0
    return group == 0 ? lines : lines.map { extremes($0, group: group) }
}

/// The lowest and the highest point of each few, in the order of time.
func extremes(_ line: [LinePoint], group: Int) -> [LinePoint] {
    stride(from: 0, to: line.count, by: group).flatMap { start -> [LinePoint] in
        let few = line[start..<min(start + group, line.count)]
        guard let low = few.min(by: { $0.value < $1.value }), let high = few.max(by: { $0.value < $1.value }), low.time != high.time else { return Array(few.prefix(1)) }
        return low.time < high.time ? [low, high] : [high, low]
    }
}
