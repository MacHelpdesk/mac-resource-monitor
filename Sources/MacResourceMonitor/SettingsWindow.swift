import SwiftUI

/// What is seldom changed, apart from the window that is opened to look at the numbers.
struct SettingsWindow: View {
    @Bindable var monitor: Monitor
    @AppStorage(.memoryFirst) private var memoryFirst = false
    @AppStorage(MemoryStyle.key) private var memoryStyle = MemoryStyle.left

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
            Section("紀錄") {
                Picker("保留最近", selection: $monitor.keptHours) {
                    ForEach(Monitor.choicesOfHours, id: \.self) { Text("\($0) 小時").tag($0) }
                }
                .pickerStyle(.segmented)
                Text("圖會顯示這段時間，更早的紀錄自動刪除。改短之後，一分鐘內會刪掉多出來的，刪了就回不來。").font(.callout).foregroundStyle(.secondary)
            }
            Section("保護") {
                Toggle("RAM 快用完時，暫停正在暴增的程式", isOn: $monitor.guards)
                Text("暫停後會問你要繼續還是結束，不會自己結束程式。").font(.callout).foregroundStyle(.secondary)
            }
            if let problem = monitor.problem { Label(problem, systemImage: "xmark.octagon").foregroundStyle(.red) }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        // It can be changed in the settings of macOS too.
        .onAppear { monitor.readStartsAtLogin() }
    }
}
