import AppKit
import SwiftUI

/// What is seldom changed, apart from the window that is opened to look at the numbers.
struct SettingsWindow: View {
    @Bindable var monitor: Monitor
    @AppStorage(.memoryFirst) private var memoryFirst = false
    @AppStorage(MemoryStyle.key) private var memoryStyle = MemoryStyle.left
    @AppStorage(.menuBarSpace) private var space = defaultMenuBarSpace
    /// Waits for the user to agree that the older records are deleted.
    @State private var hoursToAsk: Int?

    var body: some View {
        Form {
            Section("一般") {
                Toggle("登入時啟動", isOn: Binding { monitor.startsAtLogin } set: { monitor.setStartsAtLogin($0) })
            }
            Section("顯示") {
                Picker("左邊顯示", selection: $memoryFirst) {
                    Text("CPU").tag(false)
                    Text("RAM").tag(true)
                }
                .pickerStyle(.segmented)
                Picker("RAM 顯示", selection: $memoryStyle) {
                    ForEach(MemoryStyle.allCases, id: \.self) { Text($0.name).tag($0) }
                }
                .pickerStyle(.segmented)
                Text("選單列和主視窗都照這兩個設定，GPU 一直在中間。「剩下」和「已用」的單位是 GB。").font(.callout).foregroundStyle(.secondary)
            }
            Section("選單列") {
                LabeledContent("數字的間距") {
                    HStack {
                        Slider(value: Binding { Double(space) } set: { space = Int($0.rounded()) }, in: 0...12, step: 1).labelsHidden().frame(width: 180)
                        Text("\(space) 點").monospacedDigit().frame(width: 40, alignment: .trailing)
                        Stepper("數字的間距", value: $space, in: 0...12).labelsHidden()
                    }
                }
            }
            Section("紀錄") {
                Picker("保留", selection: Binding { monitor.keptHours } set: { hours in
                    if monitor.keptHours == 0, hours != 0, monitor.hasArchived { hoursToAsk = hours } else { monitor.keptHours = hours }
                }) {
                    ForEach(Monitor.choicesOfHours, id: \.self) { Text($0 == 0 ? "不刪除" : "\($0) 小時").tag($0) }
                }
                .pickerStyle(.segmented)
                Text(monitor.keptHours == 0
                     ? "圖顯示最近 24 小時，更早的留在檔案裡，每月一個。App 一直開著的話，一年約 400 MB。"
                     : "圖顯示這段時間，更早的紀錄自動刪除。改短之後，一分鐘內會刪掉多出來的，刪了就回不來。")
                    .font(.callout).foregroundStyle(.secondary)
                Button("在 Finder 顯示紀錄") { NSWorkspace.shared.open(monitor.folder) }
            }
            Section("保護") {
                Toggle("RAM 快用完時，暫停正在暴增的程式", isOn: $monitor.guards)
                Text("暫停後會問你要繼續還是結束，不會自己結束程式。").font(.callout).foregroundStyle(.secondary)
            }
            if let problem = monitor.problem { Label(problem, systemImage: "xmark.octagon").foregroundStyle(.red) }
        }
        .formStyle(.grouped)
        .confirmationDialog("要刪除更早的紀錄嗎？", isPresented: Binding { hoursToAsk != nil } set: { if !$0 { hoursToAsk = nil } }, presenting: hoursToAsk) { hours in
            Button("刪除並只留 \(hours) 小時", role: .destructive) {
                monitor.keptHours = hours
                monitor.deleteArchived()
            }
            Button("取消", role: .cancel) {}
        } message: { _ in
            Text("之前留在檔案裡的每月紀錄會一起刪除，刪了就回不來。")
        }
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        // It can be changed in the settings of macOS too.
        .onAppear { monitor.readStartsAtLogin() }
    }
}
