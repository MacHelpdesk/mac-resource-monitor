import Charts
import ResourceMonitorCore
import SwiftUI

/// From what matters most to what matters least: what waits for an answer, the course of the last hours, who uses it now.
struct MonitorWindow: View {
    let monitor: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TotalsView(percent: monitor.percent, graphics: monitor.graphicsPercent, memory: monitor.memory)
            if let problem = monitor.problem { Label(problem, systemImage: "xmark.octagon").font(.callout).foregroundStyle(.red) }
            if !monitor.paused.isEmpty { PausedSection(monitor: monitor) }
            if monitor.iconIsMissing { IconSection() }
            if let warning = monitor.warning { Label(warning, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange) }
            HistorySection(hours: monitor.keptHours, minutes: monitor.minutes, memoryLines: monitor.memoryLines, processorLines: monitor.processorLines, graphicsLines: monitor.graphicsLines)
            if let detail = monitor.detail {
                UsageSection(usages: detail.usages, memory: detail.memory.total)
                if !detail.leftovers.isEmpty { LeftoverSection(leftovers: detail.leftovers) }
                if !detail.twice.isEmpty { TwiceSection(findings: detail.twice) }
            } else {
                ProgressView("正在量測").controlSize(.small).frame(maxWidth: .infinity, minHeight: 120)
            }
            Divider()
            FooterView(monitor: monitor)
        }
        .padding(14)
        .frame(width: 520)
        // Below the menu bar the window lets what is behind it through, which makes the text hard to read.
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { monitor.opened() }
        .onDisappear { monitor.closed() }
    }
}

/// The three that this app is about, in the order that the user chose. It is the same everywhere.
private struct InOrder<Processor: View, Graphics: View, Memory: View>: View {
    @AppStorage(.memoryFirst) private var memoryFirst = false
    var apart = false
    @ViewBuilder let processor: Processor
    @ViewBuilder let graphics: Graphics
    @ViewBuilder let memory: Memory

    var body: some View {
        if memoryFirst { memory } else { processor }
        if apart { Spacer() }
        graphics
        if apart { Spacer() }
        if memoryFirst { processor } else { memory }
    }
}

private struct TotalsView: View {
    let percent: Int?
    let graphics: Int?
    let memory: Memory?
    @AppStorage(MemoryStyle.key) private var memoryStyle = MemoryStyle.left

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            InOrder(apart: true) {
                Text("CPU \(percent.map { "\($0)%" } ?? "…")").font(.title2.bold())
                Text("共 \(Machine.cores) 核").foregroundStyle(.secondary)
            } graphics: {
                Text("GPU \(graphics.map { "\($0)%" } ?? "–")").font(.title2.bold())
            } memory: {
                Text("RAM \(memory.map(memoryStyle.text) ?? "…")").font(.title2.bold())
                if let memory { Text(memoryStyle.detail(memory)).foregroundStyle(.secondary) }
            }
        }
        .monospacedDigit()
    }
}

private struct PausedSection: View {
    let monitor: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("已暫停，等你決定", systemImage: "pause.circle.fill").font(.headline).foregroundStyle(.orange)
            ForEach(monitor.questions) { one in
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(one.name)　\(Words.size(one.memory))").bold()
                    Text("來自 \(one.origin)，\(one.time.formatted(date: .omitted, time: .shortened)) 暫停").font(.callout).foregroundStyle(.secondary)
                    HStack {
                        Button(one.members.count > 1 ? "全部繼續" : "繼續執行") { monitor.resume(one) }.help("之後不會再暫停")
                        Button(one.members.count > 1 ? "全部結束" : "結束", role: .destructive) { monitor.end(one) }.help("佔用的 RAM 會釋放，沒有儲存的內容會遺失")
                    }
                    .disabled(monitor.ending.contains(one.id))
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.12), in: .rect(cornerRadius: 8))
    }
}

private struct IconSection: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("選單列放不下這個 App 的圖示", systemImage: "menubar.arrow.up.rectangle").font(.headline)
            Text("macOS 只放得下一部分圖示，新的 App 排在最後。結束幾個用不到的選單列 App，圖示就有位置。出現後按住 ⌘ 往右拖，比較不會再被擠掉。")
            Text("App 照常運作。再開一次 App，就會看到這個視窗。").foregroundStyle(.secondary)
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary, in: .rect(cornerRadius: 8))
    }
}

private struct UsageSection: View {
    let usages: [Usage]
    let memory: Double
    @AppStorage("order") private var order = Order.mixed
    @State private var showsSessions = false

    var body: some View {
        let (shown, rest) = ranked(usages, by: order, cores: Double(Machine.cores), memory: memory, limit: 8)
        VStack(spacing: 5) {
            UsageHeader(order: $order)
            ForEach(shown) { group in
                if group.parts.isEmpty {
                    UsageRow(name: group.name, cores: group.cores, graphics: group.graphics, memory: group.memory, total: memory)
                } else {
                    Button { showsSessions.toggle() } label: {
                        UsageRow(name: group.name, cores: group.cores, graphics: group.graphics, memory: group.memory, total: memory, open: showsSessions)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(showsSessions ? "收起各個 session" : "列出各個 session")
                    if showsSessions { SessionRows(sessions: group.parts, order: order, memory: memory) }
                }
            }
            if !rest.isEmpty { RestRow(name: "其他 \(rest.count) 項", rest: rest, memory: memory) }
        }
    }
}

/// A number and its bar are one group: they are close to each other, and far from the next group. The bar comes after the
/// number, as the numbers end at one line, and so the distance is the same for short and long ones.
private enum Column {
    static let bar: CGFloat = 40, cores: CGFloat = 48, graphics: CGFloat = 38, memory: CGFloat = 60
    static let inside: CGFloat = 6, between: CGFloat = 20
}

private struct UsageHeader: View {
    @Binding var order: Order

    var body: some View {
        HStack(spacing: Column.between) {
            Text(title).help("綜合：CPU、GPU 或 RAM，用得最多的那一種佔整台 Mac 的比例").frame(maxWidth: .infinity, alignment: .leading)
            InOrder {
                ColumnButton(title: "CPU", column: .cores, width: Column.cores, order: $order)
            } graphics: {
                ColumnButton(title: "GPU", column: .graphics, width: Column.graphics, order: $order)
            } memory: {
                ColumnButton(title: "RAM", column: .memory, width: Column.memory, order: $order)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }

    private var title: String {
        switch order {
        case .mixed: "綜合排序"
        case .cores: "依 CPU 排序"
        case .graphics: "依 GPU 排序"
        case .memory: "依 RAM 排序"
        }
    }
}

private struct ColumnButton: View {
    let title: String
    let column: Order
    /// Of the numbers below, at whose end the title ends too.
    let width: CGFloat
    @Binding var order: Order

    var body: some View {
        let isChosen = order == column
        Button { order = order.choosing(column) } label: {
            HStack(spacing: Column.inside) {
                Text(title).fontWeight(isChosen ? .semibold : .regular).frame(width: width, alignment: .trailing)
                Image(systemName: isChosen ? "chevron.down" : "chevron.up.chevron.down").font(.caption2).frame(width: Column.bar, alignment: .leading)
            }
            .foregroundStyle(isChosen ? .primary : .secondary)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(isChosen ? "回到綜合排序" : "依\(title)排序")
        .accessibilityLabel("依\(title)排序")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

private struct SessionRows: View {
    let sessions: [Usage]
    let order: Order
    let memory: Double

    var body: some View {
        let (shown, rest) = ranked(sessions, by: order, cores: Double(Machine.cores), memory: memory, limit: 6)
        ForEach(shown) { UsageRow(name: $0.name, cores: $0.cores, graphics: $0.graphics, memory: $0.memory, total: memory, indent: 16).foregroundStyle(.secondary) }
        if !rest.isEmpty { RestRow(name: "其他 \(rest.count) 個資料夾", rest: rest, memory: memory, indent: 16) }
    }
}

private struct RestRow: View {
    let name: String
    let rest: [Usage]
    let memory: Double
    var indent: CGFloat = 0

    var body: some View {
        UsageRow(name: name, cores: rest.reduce(0) { $0 + $1.cores }, graphics: rest.reduce(0) { $0 + $1.graphics }, memory: rest.reduce(0) { $0 + $1.memory }, total: memory, indent: indent).foregroundStyle(.secondary)
    }
}

private struct UsageRow: View {
    let name: String
    let cores: Double
    let graphics: Double
    let memory: Double
    /// The memory of the Mac.
    let total: Double
    var open: Bool?
    var indent: CGFloat = 0

    var body: some View {
        HStack(spacing: Column.between) {
            HStack(spacing: Column.inside) {
                if let open { Image(systemName: "chevron.right").rotationEffect(.degrees(open ? 90 : 0)).font(.caption).foregroundStyle(.secondary) }
                Text(name).lineLimit(1).truncationMode(.middle).padding(.leading, indent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // All are parts of the whole Mac, so that their lengths can be compared.
            InOrder {
                UsageCell(text: "\(Words.cores(cores)) 核", isNothing: cores < 0.05, part: cores / Double(Machine.cores), color: .processor, width: Column.cores)
            } graphics: {
                UsageCell(text: Words.percent(graphics), isNothing: graphics < 0.005, part: graphics, color: .graphics, width: Column.graphics)
            } memory: {
                UsageCell(text: Words.size(memory), isNothing: false, part: memory / total, color: .memory, width: Column.memory)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct UsageCell: View {
    let text: String
    /// It reads as zero. Paler, so that what is used stands out.
    let isNothing: Bool
    let part: Double
    let color: Color
    let width: CGFloat

    var body: some View {
        HStack(spacing: Column.inside) {
            Text(text).monospacedDigit().foregroundStyle(isNothing ? AnyShapeStyle(.secondary) : AnyShapeStyle(.foreground)).lineLimit(1).frame(width: width, alignment: .trailing)
            PartBar(part: part, color: color)
        }
    }
}

private struct PartBar: View {
    let part: Double
    let color: Color

    // A `ProgressView` draws nothing and a twentieth alike.
    var body: some View {
        Rectangle().fill(.quaternary)
            .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: Column.bar * min(max(part, 0), 1)) }
            .frame(width: Column.bar, height: 6)
            .clipShape(.rect(cornerRadius: 2))
            .accessibilityHidden(true)
    }
}

private struct LeftoverSection: View {
    let leftovers: [Leftover]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("可能殘留", systemImage: "questionmark.circle").font(.headline).help("開它的程式已經不在，它還在用 CPU。要不要結束由你決定。")
            ForEach(leftovers.prefix(5)) { one in
                Text("\(one.name)（\(String(one.id))）　跑了 \(Words.time(one.age))，CPU 時間 \(Words.time(one.used))").font(.callout).textSelection(.enabled)
            }
            if leftovers.count > 5 { Text("還有 \(leftovers.count - 5) 個").font(.callout).foregroundStyle(.secondary) }
        }
    }
}

private struct TwiceSection: View {
    let findings: [Residents.Finding]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("常駐程式開了不只一份", systemImage: "square.on.square").font(.headline)
                .help("同一個 session 以相同的參數開了兩份以上，通常是設定了兩次；或是 session 結束後留下來的。")
            ForEach(findings.prefix(5), id: \.key) { one in
                switch one.kind {
                case .twice(let sessions): Text("\(one.name)　\(sessions) 個 session 裡共 \(one.ids.count) 份，CPU \(Words.smallCores(one.cores))，\(Words.size(one.memory))").font(.callout)
                case .left: Text("\(one.name)　\(one.ids.count) 份沒有 session，CPU \(Words.smallCores(one.cores))，\(Words.size(one.memory))").font(.callout)
                }
            }
            if findings.count > 5 { Text("還有 \(findings.count - 5) 個").font(.callout).foregroundStyle(.secondary) }
        }
    }
}

private struct HistorySection: View {
    let hours: Int
    let minutes: [Minute]
    let memoryLines: [[LinePoint]]
    let processorLines: [[LinePoint]]
    let graphicsLines: [[LinePoint]]
    private static let memoryOpacity = 0.22
    @State private var pointer = Pointer()
    @AppStorage(.memoryFirst) private var memoryFirst = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Text("最近 \(hours) 小時").font(.headline)
                Spacer()
                if minutes.count > 1 {
                    InOrder { HistoryKey(name: "CPU", color: .processor, height: 2) } graphics: { HistoryKey(name: "GPU", color: .graphics, height: 2) } memory: { HistoryKey(name: "RAM", color: .memory, opacity: Self.memoryOpacity, height: 8) }
                }
            }
            if minutes.count < 2 {
                Text("每分鐘記一次，幾分鐘後這裡會有圖。").font(.callout).foregroundStyle(.secondary)
            } else {
                // All are drawn as parts of the whole Mac. So each axis goes from nothing to all there is, and they can be compared.
                let memory = Double(ProcessInfo.processInfo.physicalMemory)
                Chart {
                    // The memory is a level: all is well as long as it stays below the top. So it is behind and pale, and
                    // the two that come and go are lines.
                    ForEach(memoryLines, id: \.first?.time) { line in
                        ForEach(line) {
                            AreaMark(x: .value("時間", $0.time), y: .value("RAM", $0.value / memory), series: .value("段", "RAM \(line[0].time)"), stacking: .unstacked)
                                .foregroundStyle(Color.memory.opacity(Self.memoryOpacity))
                        }
                    }
                    plot("GPU", graphicsLines, from: 0, color: .graphics)
                    plot("CPU", processorLines, from: graphicsLines.count, color: .processor)
                }
                .chartXAxis {
                    // On its own the axis names the day after midnight, which leaves no room for the time.
                    AxisMarks { mark in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [4, 3]))
                        // The name of a time goes to the right of its line. Next to the end there is no room for it.
                        if let time = mark.as(Date.self), let first = minutes.first?.time, let last = minutes.last?.time,
                           last.timeIntervalSince(time) > last.timeIntervalSince(first) * 0.1 {
                            AxisValueLabel(format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute())
                        }
                    }
                }
                .chartYScale(domain: 0...1)
                .chartYAxis {
                    AxisMarks(position: memoryFirst ? .trailing : .leading, values: [0, 0.5, 1]) { mark in
                        AxisGridLine()
                        AxisValueLabel { Text(Words.percent(mark.as(Double.self) ?? 0)) }
                    }
                    AxisMarks(position: memoryFirst ? .leading : .trailing, values: [0, 0.5, 1]) { mark in
                        AxisValueLabel { Text("\(Words.gigabytes((mark.as(Double.self) ?? 0) * memory)) GB") }
                    }
                }
                .chartOverlay { PointerLine(pointer: pointer, minutes: minutes, chart: $0) }
                .frame(height: 90)
                ChosenMinute(pointer: pointer, minutes: minutes)
            }
        }
    }

    /// Each stretch is a line of its own: one across the time without a record would look measured.
    private func plot(_ name: String, _ lines: [[LinePoint]], from first: Int, color: Color) -> some ChartContent {
        let points = lines.enumerated().flatMap { index, line in line.map { PlotPoint(time: $0.time, value: min(max($0.value, 0), 1), line: first + index) } }
        return LinePlot(points, x: .value("時間", \.time), y: .value(name, \.value), series: .value("段", \.line))
            .foregroundStyle(color).lineStyle(StrokeStyle(lineWidth: 1, lineJoin: .round))
    }
}

private struct PlotPoint: Identifiable {
    let time: Date
    let value: Double
    let line: Int
    var id: Date { time }
}

/// Where the pointer is. Apart from the chart, whose thousands of points would be drawn anew with each move.
@MainActor @Observable
private final class Pointer {
    var time: Date?
}

private struct PointerLine: View {
    let pointer: Pointer
    let minutes: [Minute]
    let chart: ChartProxy

    var body: some View {
        GeometryReader { place in
            let frame = chart.plotFrame.map { place[$0] }
            Rectangle().fill(.clear).contentShape(.rect).onContinuousHover { phase in
                if case .active(let point) = phase, let frame { pointer.time = chart.value(atX: point.x - frame.minX) } else { pointer.time = nil }
            }
            if let frame, let minute = pointer.time.flatMap({ recorded(near: $0, in: minutes) }), let x = chart.position(forX: minute.time) {
                Rectangle().fill(.secondary).frame(width: 1, height: frame.height).position(x: frame.minX + x, y: frame.midY).allowsHitTesting(false)
            }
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

private struct ChosenMinute: View {
    let pointer: Pointer
    let minutes: [Minute]
    @AppStorage(.memoryFirst) private var memoryFirst = false

    var body: some View {
        // None: there is no record of that time.
        let minute = pointer.time.map { recorded(near: $0, in: minutes) } ?? minutes.last
        VStack(alignment: .leading, spacing: 2) {
            Text(minute.map { "\($0.time.formatted(date: .omitted, time: .shortened))　\(uses($0))" } ?? "這段時間沒有紀錄").bold()
            Text((minute?.top ?? []).prefix(3).map { "\($0.name) \(Words.cores($0.cores))" }.joined(separator: "、")).lineLimit(1, reservesSpace: true).foregroundStyle(.secondary)
        }
        .font(.callout)
        .monospacedDigit()
    }

    /// Each as a part of all there is.
    private func uses(_ minute: Minute) -> String {
        let all = [
            "CPU \(Words.cores(minute.cores)) / \(Machine.cores) 核",
            minute.graphics.map { "GPU \(Int(($0 * 100).rounded())) / 100%" },
            "RAM \(Words.steadyGigabytes(minute.held)) / \(Words.gigabytes(Double(ProcessInfo.processInfo.physicalMemory))) GB",
        ].compactMap(\.self)
        return (memoryFirst ? all.reversed() : all).joined(separator: "　")
    }
}

private struct FooterView: View {
    let monitor: Monitor

    var body: some View {
        HStack {
            Button("設定…") { monitor.showsSettings() }.keyboardShortcut(",")
            Spacer()
            Button("結束 App") { NSApp.terminate(nil) }.help(monitor.paused.isEmpty ? "結束這個 App" : "已暫停的程式會維持暫停，下次開啟時再問你")
        }
    }
}
