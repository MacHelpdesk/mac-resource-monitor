import ResourceMonitorCore
import ServiceManagement
import SwiftUI

@main
enum Main {
    static func main() {
        // For a terminal, and to check the numbers against other tools.
        if CommandLine.arguments.contains("--print") { return printOnce() }
        MonitorApp.main()
    }

    private static func printOnce() {
        let login = switch SMAppService.mainApp.status {
        case .enabled: "開"
        case .notRegistered: "關"
        case .requiresApproval: "在系統設定裡被關掉"
        case .notFound: "系統找不到這個 App"
        @unknown default: "不明"
        }
        print("登入時啟動：\(login)")
        guard let first = Machine.counters() else { return print("讀不到這台 Mac 的 CPU 用量。") }
        let before = Machine.programs(), graphicsBefore = Machine.graphics(), start = Date()
        Thread.sleep(forTimeInterval: 2)
        guard let second = Machine.counters(), let memory = Machine.memory() else { return print("讀不到這台 Mac 的用量。") }
        let programs = Machine.programs(), graphics = Machine.graphics(), seconds = Date().timeIntervalSince(start), ticks = second.ticks(since: first), busy = ticks.busy / max(ticks.busy + ticks.idle, 1) * Double(Machine.cores)
        print("CPU \(Words.cores(busy)) / \(Machine.cores) 核　GPU \(Machine.graphicsPart().map(Words.percent) ?? "–")　RAM \(Words.size(memory.held)) / \(Words.size(memory.total))")
        for group in usages(before, programs, seconds: seconds, busy: busy, graphics: graphics.parts(since: graphicsBefore, seconds: seconds), folder: Machine.folder) where group.cores >= 0.05 || group.graphics >= 0.01 || group.kind == .claudeCode {
            print("\(Words.cores(group.cores)) 核\tGPU \(Words.percent(group.graphics))\t\(Words.size(group.memory))\t\(group.name)")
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
    private var settings: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A notification can be off or silenced, and the menu bar can be full. This window is seen in any case, and does
        // not take the keyboard from what the user is doing.
        monitor.asks = { [weak self] in self?.showWindow().orderFrontRegardless() }
        monitor.showsSettings = { [weak self] in self?.showSettings() }
        if !monitor.paused.isEmpty { monitor.asks() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        let window = showWindow()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        return false
    }

    private func showSettings() {
        let window = settings ?? NSWindow(contentViewController: NSHostingController(rootView: SettingsWindow(monitor: monitor)))
        window.title = "設定"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        if settings == nil { window.center() }
        settings = window
        // The app has no icon in the Dock. Without this the window would open behind the others.
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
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

let defaultMenuBarSpace = 3

private struct MenuBarLabel: View {
    let monitor: Monitor
    @AppStorage(.memoryFirst) private var memoryFirst = false
    @AppStorage(MemoryStyle.key) private var memoryStyle = MemoryStyle.left
    @AppStorage(.menuBarSpace) private var space = defaultMenuBarSpace

    var body: some View {
        if monitor.paused.isEmpty {
            Image(nsImage: .menuBar(processor: monitor.percent, graphics: monitor.graphicsPercent, memory: monitor.memory, style: memoryStyle, memoryFirst: memoryFirst, space: Double(space) + 1))
                .accessibilityLabel("CPU 用量 \(monitor.percent.map { "\($0)%" } ?? "不明")，GPU 用量 \(monitor.graphicsPercent.map { "\($0)%" } ?? "不明")，RAM \(monitor.memory.map(memoryStyle.text) ?? "不明")")
        } else {
            Label("已暫停 \(monitor.questions.count)", systemImage: "exclamationmark.triangle.fill").labelStyle(.titleAndIcon)
        }
    }
}

extension String {
    /// The setting for which of the two is on the left.
    static let memoryFirst = "memoryFirst"
    /// The setting for the points between the numbers on the menu bar.
    static let menuBarSpace = "menuBarSpace"
}

private extension NSImage {
    /// The numbers, each in its colour: how busy the two processors are, and the memory in the way that the user
    /// chose. The menu bar draws text in one colour only, so this is an image.
    static func menuBar(processor: Int?, graphics: Int?, memory: Memory?, style: MemoryStyle, memoryFirst: Bool, space: Double) -> NSImage {
        let all = [
            MenuBarColumn(letter: "C", value: processor.map { "\($0)%" }, usual: "00%", color: .menuBarProcessor),
            MenuBarColumn(letter: "G", value: graphics.map { "\($0)%" }, usual: "00%", color: .menuBarGraphics),
            MenuBarColumn(letter: "R", value: memory.map(style.short), usual: style == .percent ? "00%" : "00.0", color: .menuBarMemory),
        ]
        let columns = memoryFirst ? all.reversed() : all
        // The last one needs no space after it.
        let width = columns.reduce(-space) { $0 + $1.width + space }, height = columns.map(\.height).max() ?? 0
        // Drawn anew when the menu bar turns light or dark, and the colours follow.
        let image = NSImage(size: NSSize(width: width.rounded(.up), height: height.rounded(.up)), flipped: false) { _ in
            var x = 0.0
            for column in columns {
                column.fitted.draw(at: NSPoint(x: x, y: 0))
                x += column.width + space
            }
            return true
        }
        image.isTemplate = false
        return image
    }
}

/// Has the same width at all times, so that the letters never move. A single digit would leave a gap in the room for two.
/// So the more digits, the narrower they are: one is drawn as usual, and two in a narrow font that needs hardly more.
private struct MenuBarColumn {
    let letter: String
    let value: String?
    /// With two digits.
    let usual: String
    let color: NSColor

    var width: Double { text(usual, .condensed).size().width }
    var height: Double { text(usual, .condensed).size().height }

    var fitted: NSAttributedString {
        guard let value, value.count >= usual.count else { return text(value ?? "–", .standard) }
        guard value.count > usual.count else { return text(value, .condensed) }
        let width = width, all = stride(from: 12.0, through: 9, by: -0.5).map { text(value, .compressed, size: $0) }
        return all.first { $0.size().width <= width } ?? all[all.count - 1]
    }

    private func text(_ value: String, _ digits: NSFont.Width, size: Double = 12) -> NSAttributedString {
        let font = NSFont.systemFont(ofSize: size, weight: .medium, width: digits)
        // Each digit as wide as the others.
        let even = font.fontDescriptor.addingAttributes([.featureSettings: [[NSFontDescriptor.FeatureKey.typeIdentifier: kNumberSpacingType, .selectorIdentifier: kMonospacedNumbersSelector]]])
        let text = NSMutableAttributedString(string: letter, attributes: [.font: NSFont.systemFont(ofSize: 14, weight: .heavy), .foregroundColor: color, .kern: 2])
        text.append(NSAttributedString(string: value, attributes: [.font: NSFont(descriptor: even, size: size) ?? font, .foregroundColor: color]))
        return text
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
