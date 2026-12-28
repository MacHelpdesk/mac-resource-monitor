import ResourceMonitorCore
import SwiftUI

@main
enum Main {
    static func main() {
        // For a terminal, and to check the numbers against other tools.
        if CommandLine.arguments.contains("--print") { return printOnce() }
        MonitorApp.main()
    }

    private static func printOnce() {
        guard let first = Machine.counters() else { return print("讀不到這台 Mac 的 CPU 用量。") }
        let before = Machine.programs(), start = Date()
        Thread.sleep(forTimeInterval: 2)
        guard let second = Machine.counters(), let memory = Machine.memory() else { return print("讀不到這台 Mac 的用量。") }
        let programs = Machine.programs(), seconds = Date().timeIntervalSince(start), ticks = second.ticks(since: first), busy = ticks.busy / max(ticks.busy + ticks.idle, 1) * Double(Machine.cores)
        print("CPU \(Words.cores(busy)) / \(Machine.cores) 核　記憶體 \(Words.size(memory.held)) / \(Words.size(memory.total))")
        for group in usages(before, programs, seconds: seconds, busy: busy, folder: Machine.folder) where group.cores >= 0.05 || group.kind == .claudeCode {
            print("\(Words.cores(group.cores)) 核\t\(Words.size(group.memory))\t\(group.name)")
            for part in group.parts { print("  \(Words.cores(part.cores)) 核\t\(Words.size(part.memory))\t\(part.name)") }
        }
        guard let jobs = Machine.jobs() else { return print("問不到 launchd 的名單，沒有找殘留的程式。") }
        for one in leftovers(programs, jobs: jobs) { print("可能殘留：\(one.name)（\(one.id)），跑了 \(Words.time(one.age))，CPU 時間 \(Words.time(one.used))") }
        for one in Residents(programs, arguments: Machine.arguments).findings.map({ $0.measured(programs, before: before, seconds: seconds) }) { print("重複或沒有 session：\(one.name)，\(one.ids.count) 份，CPU \(Words.smallCores(one.cores))，\(Words.size(one.memory))") }
    }
}

struct MonitorApp: App {
    @NSApplicationDelegateAdaptor private var delegate: Delegate

    var body: some Scene {
        MenuBarExtra {
            MonitorWindow(monitor: delegate.monitor).background(WindowFitter())
        } label: {
            MenuBarLabel(monitor: delegate.monitor)
        }
        .menuBarExtraStyle(.window)
    }
}

/// A full menu bar hides new items. So opening the app once more shows the same in a window.
@MainActor
private final class Delegate: NSObject, NSApplicationDelegate {
    let monitor = Monitor()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A notification can be off or silenced, and the menu bar can be full. This window is seen in any case, and does
        // not take the keyboard from what the user is doing.
        monitor.asks = { [weak self] in self?.showWindow().orderFrontRegardless() }
        if !monitor.paused.isEmpty { monitor.asks() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        let window = showWindow()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        return false
    }

    private func showWindow() -> NSWindow {
        let window = window ?? NSWindow(contentViewController: NSHostingController(rootView: MonitorWindow(monitor: monitor)))
        window.title = "Mac Resource Monitor"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.level = monitor.paused.isEmpty ? .normal : .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        if self.window == nil { window.center() }
        self.window = window
        return window
    }
}

private struct MenuBarLabel: View {
    let monitor: Monitor

    var body: some View {
        if monitor.paused.isEmpty {
            Label(monitor.percent.map { "\($0)%" } ?? "CPU", systemImage: "cpu").labelStyle(.titleAndIcon).monospacedDigit().accessibilityLabel("CPU 用量 \(monitor.percent ?? 0)%")
        } else {
            Label("已暫停 \(monitor.questions.count)", systemImage: "exclamationmark.triangle.fill").labelStyle(.titleAndIcon)
        }
    }
}

/// Gives the menu bar's window the height of what it shows. On its own the window grows but does not shrink, and centers
/// what is left: a list that is folded would leave a gap below the menu bar.
private struct WindowFitter: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { Fitter() }
    func updateNSView(_ view: NSView, context: Context) {}

    /// As large as what it is the background of.
    private final class Fitter: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            NotificationCenter.default.removeObserver(self)
            // What changed while the window was closed counts when it opens.
            if let window { NotificationCenter.default.addObserver(self, selector: #selector(fit), name: NSWindow.didChangeOcclusionStateNotification, object: window) }
        }

        override func setFrameSize(_ size: NSSize) {
            super.setFrameSize(size)
            // Not while SwiftUI is still laying out.
            Task { [weak self] in self?.fit() }
        }

        @objc private func fit() {
            guard let window, window.isVisible, bounds.height > 0 else { return }
            let old = window.frame
            var new = window.frameRect(forContentRect: NSRect(origin: .zero, size: bounds.size))
            guard abs(new.height - old.height) >= 1 else { return }
            new.origin = NSPoint(x: old.minX, y: old.maxY - new.height)
            new.size.width = old.width
            window.setFrame(new, display: true)
        }
    }
}
