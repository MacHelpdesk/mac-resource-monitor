import ResourceMonitorCore
import SwiftUI

/// The last hours. It is drawn here and not by Swift Charts, which holds 168 MB for it as long as the window is open.
struct HistorySection: View {
    let hours: Int
    let minutes: [Minute]
    let memoryLines: [[LinePoint]]
    let processorLines: [[LinePoint]]
    let graphicsLines: [[LinePoint]]
    fileprivate static let memoryOpacity = 0.22
    fileprivate static let height: CGFloat = 90
    @State private var pointer = Pointer()
    @AppStorage(.memoryFirst) private var memoryFirst = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("最近 \(hours) 小時").font(.headline)
                Spacer()
                if minutes.count > 1 {
                    InOrder { HistoryKey(name: "CPU", color: .processor, height: 2) } graphics: { HistoryKey(name: "GPU", color: .graphics, height: 2) } memory: { HistoryKey(name: "RAM", color: .memory, opacity: Self.memoryOpacity, height: 8) }
                }
            }
            if let first = minutes.first?.time, let last = minutes.last?.time, first < last {
                // All are drawn as parts of the whole Mac. So each scale goes from nothing to all there is, and they can be compared.
                let memory = Double(ProcessInfo.processInfo.physicalMemory), span = Span(first: first, last: last)
                let parts = ["100%", "50%", "0%"], sizes = [1, 0.5, 0].map { "\(Words.gigabytes($0 * memory)) GB" }
                HStack(alignment: .top, spacing: 5) {
                    Scale(names: memoryFirst ? sizes : parts, alignment: .trailing)
                    ZStack {
                        Grid(times: timeTicks(from: first, to: last), span: span)
                        // The memory is a level: all is well as long as it stays below the top. So it is behind and pale,
                        // and the two that come and go are lines.
                        Curve(lines: memoryLines, all: memory, span: span, isArea: true).fill(Color.memory.opacity(Self.memoryOpacity))
                        Curve(lines: graphicsLines, span: span).stroke(Color.graphics, style: StrokeStyle(lineWidth: Look.shared.width, lineJoin: .round))
                        Curve(lines: processorLines, span: span).stroke(Color.processor, style: StrokeStyle(lineWidth: Look.shared.width, lineJoin: .round))
                    }
                    .frame(height: Self.height)
                    .accessibilityElement()
                    .accessibilityLabel("最近 \(hours) 小時的 CPU、GPU 與 RAM")
                    .overlay { PointedMinute(pointer: pointer, minutes: minutes, span: span) }
                    .padding(.bottom, 16)
                    Scale(names: memoryFirst ? parts : sizes, alignment: .leading)
                }
            } else {
                Text("每分鐘記一次，幾分鐘後這裡會有圖。").font(.callout).foregroundStyle(.secondary)
            }
        }
    }
}

/// The time from the left to the right side of the chart.
private struct Span: Equatable {
    let first: Date
    let last: Date

    /// From 0 to 1.
    func part(_ time: Date) -> Double { time.timeIntervalSince(first) / last.timeIntervalSince(first) }
    func time(_ part: Double) -> Date { first + part * last.timeIntervalSince(first) }
}

/// Each stretch is a line of its own: one across the time without a record would look measured.
private struct Curve: Shape {
    let lines: [[LinePoint]]
    var all = 1.0
    let span: Span
    var isArea = false

    func path(in rect: CGRect) -> Path {
        Path { path in
            for line in lines {
                let points = line.map { CGPoint(x: rect.minX + min(max(span.part($0.time), 0), 1) * rect.width, y: rect.maxY - min(max($0.value / all, 0), 1) * rect.height) }
                guard let first = points.first, let last = points.last else { continue }
                path.addLines(points)
                guard isArea else { continue }
                path.addLine(to: CGPoint(x: last.x, y: rect.maxY))
                path.addLine(to: CGPoint(x: first.x, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}

private struct Scale: View {
    /// From the top to the bottom.
    let names: [String]
    let alignment: HorizontalAlignment
    private static let line: CGFloat = 14

    var body: some View {
        VStack(alignment: alignment, spacing: (HistorySection.height - 2 * Self.line) / 2) {
            ForEach(names, id: \.self) { Text($0).frame(height: Self.line) }
        }
        // The middle of a name is at its line.
        .offset(y: -Self.line / 2)
        .font(.caption)
        .monospacedDigit()
        .foregroundStyle(.secondary)
        .fixedSize()
        .accessibilityHidden(true)
    }
}

private struct Grid: View {
    let times: [Date]
    let span: Span

    var body: some View {
        GeometryReader { place in
            let size = place.size
            Path { path in
                for part in [0, 0.5, 1] {
                    path.move(to: CGPoint(x: 0, y: size.height * part))
                    path.addLine(to: CGPoint(x: size.width, y: size.height * part))
                }
            }
            .stroke(.quaternary, lineWidth: 1)
            Path { path in
                for time in times {
                    path.move(to: CGPoint(x: size.width * span.part(time), y: 0))
                    path.addLine(to: CGPoint(x: size.width * span.part(time), y: size.height))
                }
            }
            .stroke(.tertiary, style: StrokeStyle(lineWidth: 0.5, dash: [4, 3]))
            ForEach(times, id: \.self) { time in
                // Under its line, but not beyond the sides.
                Text(time.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute())).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                    .fixedSize().position(x: min(max(size.width * span.part(time), 15), size.width - 15), y: size.height + 11)
            }
        }
    }
}

/// Where the pointer is. Apart from the chart, whose thousands of points would be drawn anew with each move.
@MainActor @Observable
private final class Pointer {
    /// From the left to the right side, from 0 to 1.
    var part: Double?
}

private struct PointedMinute: View {
    let pointer: Pointer
    let minutes: [Minute]
    let span: Span

    var body: some View {
        GeometryReader { place in
            let width = place.size.width
            Rectangle().fill(.clear).contentShape(.rect).onContinuousHover { phase in
                if case .active(let point) = phase { pointer.part = min(max(point.x / width, 0), 1) } else { pointer.part = nil }
            }
            if let part = pointer.part {
                let time = span.time(part), minute = recorded(near: time, in: minutes), x = width * part, card = MinuteCard.width(minute)
                Group {
                    Rectangle().fill(.secondary).frame(width: 1, height: place.size.height).offset(x: x)
                    MinuteCard(time: minute?.time ?? time, minute: minute)
                        .offset(x: x + 10 + card <= width ? x + 10 : max(x - 10 - card, 0), y: 4)
                }
                .allowsHitTesting(false)
            }
        }
    }
}

private struct MinuteCard: View {
    let time: Date
    /// None: there is no record of that time.
    let minute: Minute?

    static func width(_ minute: Minute?) -> CGFloat { minute == nil ? 116 : 200 }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(time.formatted(date: .omitted, time: .shortened)).bold()
                Spacer()
                Text(minute == nil ? "沒有紀錄" : "這分鐘的平均").foregroundStyle(.secondary)
            }
            if let minute {
                InOrder {
                    row("CPU", "\(Words.cores(minute.cores)) / \(Machine.cores) 核", color: .processor)
                } graphics: {
                    if let graphics = minute.graphics { row("GPU", Words.percent(graphics), color: .graphics) }
                } memory: {
                    row("RAM", "\(Words.steadyGigabytes(minute.held)) / \(Words.gigabytes(Double(ProcessInfo.processInfo.physicalMemory))) GB", color: .memory)
                }
                if !minute.top.isEmpty {
                    Divider()
                    Text("CPU 用最多").foregroundStyle(.secondary)
                    ForEach(minute.top.prefix(3), id: \.name) { one in
                        HStack {
                            Text(one.name).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text("\(Words.cores(one.cores)) 核")
                        }
                    }
                }
            }
        }
        .font(.caption)
        .monospacedDigit()
        .padding(8)
        .frame(width: Self.width(minute))
        .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(.separator) }
        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
    }

    private func row(_ name: String, _ value: String, color: Color) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 8, height: 8).accessibilityHidden(true)
            Text(name)
            Spacer()
            Text(value)
        }
    }
}

private struct HistoryKey: View {
    let name: String
    let color: Color
    var opacity = 1.0
    /// As the mark looks: an area or a line.
    let height: CGFloat

    var body: some View {
        HStack(spacing: 4) {
            Rectangle().fill(color.opacity(opacity)).frame(width: 12, height: height).accessibilityHidden(true)
            Text(name).font(.caption).foregroundStyle(.secondary)
        }
    }
}
