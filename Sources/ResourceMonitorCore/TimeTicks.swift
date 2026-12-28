import Foundation

/// Round times for the axis of a chart: the closest ones of which there are not too many.
public func timeTicks(from first: Date, to last: Date, most: Int = 7, calendar: Calendar = .current) -> [Date] {
    let steps = [1, 2, 5, 10, 15, 30, 60, 120, 180, 240].map { Double($0) * 60 }, length = last.timeIntervalSince(first)
    guard length > 0, let step = steps.first(where: { length / $0 <= Double(most) }) ?? steps.last else { return [] }
    // From midnight, so that every three hours means 3, 6 and 9.
    let midnight = calendar.startOfDay(for: first), start = (first.timeIntervalSince(midnight) / step).rounded(.up)
    return stride(from: start * step, through: last.timeIntervalSince(midnight), by: step).map { midnight + $0 }
}
