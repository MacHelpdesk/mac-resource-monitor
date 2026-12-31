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
            HistorySection(hours: monitor.shownHours, minutes: monitor.minutes, memoryLines: monitor.memoryLines, processorLines: monitor.processorLines, graphicsLines: monitor.graphicsLines)
                // What it says next to the pointer goes over the list below.
                .zIndex(1)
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
struct InOrder<Processor: View, Graphics: View, Memory: View>: View {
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
    // Kept here and not in the rows: a row that is gone for one measurement would forget that it was open.
    // How many are listed below the row for all the others. With 0 it is closed.
    @State private var listsRest = 0
    @State private var listsSessionRest = 0
    @State private var rows = CGSize(width: 0, height: 180)
    @State private var width: CGFloat = 0
    /// 17 rows: both lists with everything closed fit without scrolling.
    private static let tallest: CGFloat = 352

    var body: some View {
        let (shown, rest) = ranked(usages, by: order, cores: Double(Machine.cores), memory: memory, limit: 8)
        VStack(spacing: 5) {
            // Where scroll bars are always shown, they take their width from the rows. The titles stay above the numbers.
            UsageHeader(order: $order).padding(.trailing, rows.width > 0 ? max(0, width - rows.width) : 0)
            // Both levels can be open at once. Keep the header and footer within reach on a laptop.
            ScrollViewReader { reader in
                ScrollView(.vertical) {
                    VStack(spacing: 5) {
                        ForEach(shown) { group in
                            if group.parts.isEmpty {
                                UsageRow(name: group.name, cores: group.cores, graphics: group.graphics, memory: group.memory, total: memory)
                            } else {
                                Button { showsSessions.toggle() } label: {
                                    UsageRow(name: group.name, cores: group.cores, graphics: group.graphics, memory: group.memory, total: memory, open: showsSessions)
                                }
                                .buttonStyle(.plain)
                                .accessibilityValue(showsSessions ? "已展開" : "已收合")
                                .accessibilityHint(showsSessions ? "收起各個 session" : "列出各個 session")
                                if showsSessions { SessionRows(sessions: group.parts, order: order, memory: memory, listsRest: $listsSessionRest) }
                            }
                        }
                        if !rest.isEmpty { RestRow(name: "其他 \(rest.count) 項", rest: rest, order: order, memory: memory, place: .list, listed: $listsRest) }
                    }
                    .onGeometryChange(for: CGSize.self) { $0.size } action: { rows = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(height: min(rows.height, Self.tallest))
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
                .onChange(of: listsRest) { if listsRest > 0 { show(.list, reader) } }
                .onChange(of: listsSessionRest) { if listsSessionRest > 0 { show(.sessions, reader) } }
            }
        }
    }

    /// What was just opened can be below the edge. After the layout, as the rows are not there before it.
    private func show(_ place: RestPlace, _ reader: ScrollViewProxy) {
        Task { reader.scrollTo(place) }
    }
}

/// The end of what a row for all the others opened, to scroll there.
private enum RestPlace { case list, sessions }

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
    @Binding var listsRest: Int

    var body: some View {
        let (shown, rest) = ranked(sessions, by: order, cores: Double(Machine.cores), memory: memory, limit: 6)
        ForEach(shown) { UsageRow(name: $0.name, cores: $0.cores, graphics: $0.graphics, memory: $0.memory, total: memory, indent: 16).foregroundStyle(.secondary) }
        if !rest.isEmpty { RestRow(name: "其他 \(rest.count) 個資料夾", rest: rest, order: order, memory: memory, indent: 16, place: .sessions, listed: $listsRest) }
    }
}

private struct RestRow: View {
    let name: String
    let rest: [Usage]
    let order: Order
    let memory: Double
    var indent: CGFloat = 0
    let place: RestPlace
    @Binding var listed: Int
    /// How many are listed at first, and how many more with each click.
    private static let page = 10

    var body: some View {
        let expanded = listed > 0
        Button { listed = expanded ? 0 : Self.page } label: {
            UsageRow(name: name, cores: rest.reduce(0) { $0 + $1.cores }, graphics: rest.reduce(0) { $0 + $1.graphics },
                     memory: rest.reduce(0) { $0 + $1.memory }, total: memory, open: expanded, indent: indent)
                .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help(expanded ? "收起明細" : "依目前排序列出用量前 \(Self.page) 項")
        .accessibilityValue(expanded ? "已展開" : "已收合")
        .accessibilityHint(expanded ? "收起明細" : "依目前排序列出用量前 \(Self.page) 項")
        if expanded {
            let details = ranked(rest, by: order, cores: Double(Machine.cores), memory: memory, limit: listed, includingSmall: true)
            VStack(spacing: 5) {
                ForEach(details.shown) { one in
                    UsageRow(name: one.name, cores: one.cores, graphics: one.graphics, memory: one.memory, total: memory, indent: indent + 16)
                        .help(one.name)
                }
                if !details.rest.isEmpty {
                    Button { listed += Self.page } label: {
                        HStack(spacing: Column.inside) {
                            Text("再列 \(min(Self.page, details.rest.count)) 項").foregroundStyle(Color.primary)
                            Text("還有 \(details.rest.count) 項，共 \(amount(details.rest))")
                        }
                        .font(.callout)
                        .padding(.leading, indent + 16).frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                Color.clear.frame(height: 0).id(place)
            }
            .foregroundStyle(.secondary)
        }
    }

    /// Of what the list is sorted by. The mixed order tells the RAM, which is what small programs add up to.
    private func amount(_ usages: [Usage]) -> String {
        switch order {
        case .cores: Words.smallCores(usages.reduce(0) { $0 + $1.cores })
        case .graphics: "GPU " + Words.percent(usages.reduce(0) { $0 + $1.graphics })
        case .mixed, .memory: Words.size(usages.reduce(0) { $0 + $1.memory })
        }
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
                if let open { Image(systemName: "chevron.right").rotationEffect(.degrees(open ? 90 : 0)).font(.caption).foregroundStyle(.secondary).accessibilityHidden(true) }
                Text(name).lineLimit(1).truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, indent)
            // All are parts of the whole Mac, so that their lengths can be compared.
            InOrder {
                UsageCell(text: cores > 0 && cores < 0.05 ? "<0.1 核" : "\(Words.cores(cores)) 核", isNothing: cores == 0, part: cores / Double(Machine.cores), color: .processor, width: Column.cores)
            } graphics: {
                UsageCell(text: graphics > 0 && graphics < 0.005 ? "<1%" : Words.percent(graphics), isNothing: graphics == 0, part: graphics, color: .graphics, width: Column.graphics)
            } memory: {
                UsageCell(text: memory > 0 && memory < 524_288 ? "<1 MB" : Words.size(memory), isNothing: memory == 0, part: memory / total, color: .memory, width: Column.memory)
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
                .help("同一個 session 在 30 秒內以相同參數啟動的副本，或是 session 結束後留下來的。這是推估。")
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
