import AppKit
import SwiftUI

/// What is seldom changed, apart from the window that is opened to look at the numbers. One page at a time, chosen from
/// the icons at the top as in other apps.
@MainActor
func settingsPages(_ monitor: Monitor) -> NSTabViewController {
    let pages = NSTabViewController()
    pages.tabStyle = .toolbar
    func add(_ name: String, _ icon: String, _ page: some View) {
        let controller = NSHostingController(rootView: page.formStyle(.grouped).frame(width: 440).fixedSize(horizontal: false, vertical: true))
        controller.sizingOptions = .preferredContentSize
        controller.title = name
        let item = NSTabViewItem(viewController: controller)
        item.label = name
        item.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
        pages.addTabViewItem(item)
    }
    add("一般", "gearshape", GeneralPage(monitor: monitor))
    add("顯示", "menubar.rectangle", NumbersPage())
    add("圖", "chart.xyaxis.line", ChartPage(look: .shared, monitor: monitor))
    add("紀錄", "clock.arrow.circlepath", RecordsPage(monitor: monitor))
    return pages
}

private struct GeneralPage: View {
    @Bindable var monitor: Monitor

    var body: some View {
        Form {
            Section {
                Toggle("登入時啟動", isOn: Binding { monitor.startsAtLogin } set: { monitor.setStartsAtLogin($0) })
            }
            Section {
                Toggle("RAM 快用完時，暫停正在暴增的程式", isOn: $monitor.guards)
                Note("暫停後會問你要繼續還是結束，不會自己結束程式。")
            }
            ProblemRow(monitor: monitor)
        }
        // It can be changed in the settings of macOS too.
        .onAppear { monitor.readStartsAtLogin() }
    }
}

private struct NumbersPage: View {
    @AppStorage(.memoryFirst) private var memoryFirst = false
    @AppStorage(MemoryStyle.key) private var memoryStyle = MemoryStyle.left
    @AppStorage(.menuBarSpace) private var space = defaultMenuBarSpace

    var body: some View {
        Form {
            Section {
                Picker("左邊顯示", selection: $memoryFirst) {
                    Text("CPU").tag(false)
                    Text("RAM").tag(true)
                }
                .pickerStyle(.segmented)
                Picker("RAM 顯示", selection: $memoryStyle) {
                    ForEach(MemoryStyle.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                Note("選單列和主視窗都照這兩個設定，GPU 一直在中間。「剩下」和「已用」的單位是 GB。")
            }
            Section {
                Points("選單列數字的間距", value: Binding { Double(space) } set: { space = Int($0) }, in: 0...12, step: 1)
            }
        }
    }
}

private struct ChartPage: View {
    @Bindable var look: Look
    let monitor: Monitor

    var body: some View {
        Form {
            Section {
                Points("線的粗細", value: $look.width, in: Look.widths, step: 0.25)
                Points("線的平滑", value: $look.smoothing, in: Look.smoothings, step: 5, unit: "秒")
                Note("平滑越多，線越好讀，但短暫的滿載會變得不明顯。")
            }
            Section {
                ColorPicker("CPU", selection: Binding { .processor } set: { look.processor = $0.hex }, supportsOpacity: false)
                ColorPicker("GPU", selection: Binding { .graphics } set: { look.graphics = $0.hex }, supportsOpacity: false)
                ColorPicker("RAM", selection: Binding { .memory } set: { look.memory = $0.hex }, supportsOpacity: false)
                Note("清單的長條和選單列用同樣的顏色。選單列的字很小，所以會自動調亮或調深，讓你看得清楚。")
            }
            Section {
                Button("恢復預設") { look.reset() }.disabled(look.isUsual)
            }
        }
        .onChange(of: look.smoothing) { monitor.smooth() }
    }
}

private struct RecordsPage: View {
    @Bindable var monitor: Monitor
    /// Waits for the user to agree that the older records are deleted.
    @State private var hoursToAsk: Int?

    var body: some View {
        Form {
            Section {
                Picker("保留", selection: Binding { monitor.keptHours } set: { hours in
                    if monitor.keptHours == 0, hours != 0, monitor.hasArchived { hoursToAsk = hours } else { monitor.keptHours = hours }
                }) {
                    ForEach(Monitor.choicesOfHours, id: \.self) { Text($0 == 0 ? "不刪除" : "\($0) 小時").tag($0) }
                }
                .pickerStyle(.segmented)
                Note(monitor.keptHours == 0
                     ? "圖顯示最近 24 小時，更早的留在檔案裡，每月一個。App 一直開著的話，一年約 400 MB。"
                     : "圖顯示這段時間，更早的紀錄自動刪除。改短之後，一分鐘內會刪掉多出來的，刪了就回不來。")
                Button("在 Finder 顯示紀錄") { NSWorkspace.shared.open(monitor.folder) }
            }
            ProblemRow(monitor: monitor)
        }
        .confirmationDialog("要刪除更早的紀錄嗎？", isPresented: Binding { hoursToAsk != nil } set: { if !$0 { hoursToAsk = nil } }, presenting: hoursToAsk) { hours in
            Button("刪除並只留 \(hours) 小時", role: .destructive) {
                monitor.keptHours = hours
                monitor.deleteArchived()
            }
            Button("取消", role: .cancel) {}
        } message: { _ in
            Text("之前留在檔案裡的每月紀錄會一起刪除，刪了就回不來。")
        }
    }
}

private struct Note: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.callout).foregroundStyle(.secondary) }
}

private struct ProblemRow: View {
    let monitor: Monitor
    var body: some View {
        if let problem = monitor.problem { Label(problem, systemImage: "xmark.octagon").foregroundStyle(.red) }
    }
}

/// A slider for a number, and arrows for one step at a time.
private struct Points: View {
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let unit: String

    init(_ name: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double, unit: String = "點") {
        (self.name, _value, self.range, self.step, self.unit) = (name, value, range, step, unit)
    }

    var body: some View {
        LabeledContent(name) {
            HStack {
                Slider(value: $value, in: range, step: step).labelsHidden().frame(width: 150)
                Text("\(value.formatted(.number.precision(.fractionLength(0...2)))) \(unit)").monospacedDigit().frame(width: 52, alignment: .trailing)
                Stepper(name, value: $value, in: range, step: step).labelsHidden()
            }
        }
    }
}
