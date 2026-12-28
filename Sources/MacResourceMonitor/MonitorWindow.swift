import Charts
import ResourceMonitorCore
import SwiftUI

struct MonitorWindow: View {
    let monitor: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TotalsView(percent: monitor.percent, memory: monitor.detail?.memory)
            if let problem = monitor.problem { Label(problem, systemImage: "xmark.octagon").font(.callout).foregroundStyle(.red) }
            if !monitor.paused.isEmpty { PausedSection(monitor: monitor) }
            if monitor.iconIsMissing { IconSection() }
            if let warning = monitor.warning { Label(warning, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.orange) }
            if let detail = monitor.detail {
                UsageSection(usages: detail.usages)
                if !detail.leftovers.isEmpty { LeftoverSection(leftovers: detail.leftovers) }
                if !detail.twice.isEmpty { TwiceSection(findings: detail.twice) }
            } else {
                ProgressView("正在量測").controlSize(.small).frame(maxWidth: .infinity, minHeight: 120)
            }
            HistorySection(minutes: monitor.minutes)
            Divider()
            FooterView(monitor: monitor)
        }
        .padding(14)
        .frame(width: 400)
        .onAppear { monitor.opened() }
        .onDisappear { monitor.closed() }
    }
}

private struct TotalsView: View {
    let percent: Int?
    let memory: Memory?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("CPU \(percent.map { "\($0)%" } ?? "…")").font(.title2.bold()).monospacedDigit()
            Text("共 \(Machine.cores) 核").foregroundStyle(.secondary)
            Spacer()
            if let memory {
                Text("記憶體 \(Words.size(memory.held)) / \(Words.size(memory.total))").monospacedDigit().foregroundStyle(.secondary)
            }
        }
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
                        Button(one.members.count > 1 ? "全部結束" : "結束", role: .destructive) { monitor.end(one) }.help("佔用的記憶體會釋放，沒有儲存的內容會遺失")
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
    @State private var showsSessions = true

    var body: some View {
        let shown = usages.prefix { $0.cores >= 0.05 }.prefix(8), rest = usages.dropFirst(shown.count)
        VStack(spacing: 5) {
            ForEach(shown) { group in
                if group.parts.isEmpty {
                    UsageRow(name: group.name, cores: group.cores, memory: group.memory)
                } else {
                    Button { showsSessions.toggle() } label: {
                        UsageRow(name: group.name, cores: group.cores, memory: group.memory, open: showsSessions)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(showsSessions ? "收起各個 session" : "列出各個 session")
                    if showsSessions { SessionRows(sessions: group.parts) }
                }
            }
            if !rest.isEmpty {
                UsageRow(name: "其他 \(rest.count) 項", cores: rest.reduce(0) { $0 + $1.cores }, memory: rest.reduce(0) { $0 + $1.memory }).foregroundStyle(.secondary)
            }
        }
    }
}

private struct SessionRows: View {
    let sessions: [Usage]

    var body: some View {
        let shown = sessions.prefix(6), rest = sessions.dropFirst(6)
        ForEach(shown) { UsageRow(name: $0.name, cores: $0.cores, memory: $0.memory).padding(.leading, 16).foregroundStyle(.secondary) }
        if !rest.isEmpty {
            UsageRow(name: "其他 \(rest.count) 個資料夾", cores: rest.reduce(0) { $0 + $1.cores }, memory: rest.reduce(0) { $0 + $1.memory })
                .padding(.leading, 16).foregroundStyle(.secondary)
        }
    }
}

private struct UsageRow: View {
    let name: String
    let cores: Double
    let memory: Double
    var open: Bool?

    var body: some View {
        HStack(spacing: 8) {
            if let open { Image(systemName: "chevron.right").rotationEffect(.degrees(open ? 90 : 0)).font(.caption).foregroundStyle(.secondary) }
            Text(name).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            ProgressView(value: min(cores / Double(Machine.cores), 1)).frame(width: 60).accessibilityHidden(true)
            Text("\(Words.cores(cores)) 核").monospacedDigit().frame(width: 56, alignment: .trailing)
            Text(Words.size(memory)).monospacedDigit().foregroundStyle(.secondary).frame(width: 66, alignment: .trailing)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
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
    let minutes: [Minute]
    @State private var time: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("最近 6 小時").font(.headline)
            if minutes.count < 2 {
                Text("每分鐘記一次，幾分鐘後這裡會有圖。").font(.callout).foregroundStyle(.secondary)
            } else {
                Chart {
                    // Each stretch is an area of its own: a line across the time without a record would look measured.
                    ForEach(stretches(minutes), id: \.first?.time) { stretch in
                        // An area needs two points, and a record is of the minute before it.
                        if stretch.count == 1 {
                            AreaMark(x: .value("時間", stretch[0].time.addingTimeInterval(-60)), y: .value("核", stretch[0].cores), series: .value("段", stretch[0].time), stacking: .unstacked)
                                .foregroundStyle(.tint.opacity(0.5))
                        }
                        ForEach(stretch) {
                            AreaMark(x: .value("時間", $0.time), y: .value("核", $0.cores), series: .value("段", stretch[0].time), stacking: .unstacked)
                                .foregroundStyle(.tint.opacity(0.5))
                        }
                    }
                    if let chosen { RuleMark(x: .value("時間", chosen.time)).foregroundStyle(.secondary) }
                }
                .chartXAxis {
                    // On its own the axis names the day after midnight, which leaves no room for the time.
                    AxisMarks(format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute())
                }
                .chartYScale(domain: 0...Double(Machine.cores))
                .chartXSelection(value: $time)
                .chartOverlay { chart in
                    // A mouse chooses by pointing, without a click.
                    GeometryReader { place in
                        Rectangle().fill(.clear).contentShape(.rect).onContinuousHover { phase in
                            if case .active(let point) = phase, let frame = chart.plotFrame { time = chart.value(atX: point.x - place[frame].minX) } else { time = nil }
                        }
                    }
                }
                .frame(height: 80)
                ChosenMinute(minute: time == nil ? minutes[minutes.count - 1] : chosen)
            }
        }
    }

    private var chosen: Minute? {
        time.flatMap { recorded(near: $0, in: minutes) }
    }
}

private struct ChosenMinute: View {
    /// None: there is no record of that time.
    let minute: Minute?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(minute.map { "\($0.time.formatted(date: .omitted, time: .shortened))　\(Words.cores($0.cores)) 核，記憶體 \(Words.size($0.held))" } ?? "這段時間沒有紀錄").bold()
            Text((minute?.top ?? []).prefix(3).map { "\($0.name) \(Words.cores($0.cores))" }.joined(separator: "、")).lineLimit(2, reservesSpace: true).foregroundStyle(.secondary)
        }
        .font(.callout)
        .monospacedDigit()
    }
}

private struct FooterView: View {
    @Bindable var monitor: Monitor

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("記憶體快用完時，暫停正在暴增的程式", isOn: $monitor.guards)
            HStack {
                Toggle("登入時啟動", isOn: Binding { monitor.startsAtLogin } set: { monitor.setStartsAtLogin($0) })
                Spacer()
                Button("結束 App") { NSApp.terminate(nil) }.help(monitor.paused.isEmpty ? "結束這個 App" : "已暫停的程式會維持暫停，下次開啟時再問你")
            }
        }
        .toggleStyle(.checkbox)
    }
}
