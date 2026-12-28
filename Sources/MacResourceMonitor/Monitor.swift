import AppKit
import Observation
import ResourceMonitorCore
import ServiceManagement

/// The state that the menu bar and the window show.
@MainActor @Observable
final class Monitor {
    /// Of the whole Mac, for the menu bar.
    private(set) var percent: Int?
    private(set) var graphicsPercent: Int?
    /// To a tenth of a GB, as it is shown, so that the menu bar is drawn anew only when that changes.
    private(set) var memory: Memory?
    private(set) var detail: Detail?
    private(set) var minutes: [Minute] = [] {
        didSet { smooth() }
    }
    private(set) var memoryLines: [[LinePoint]] = []
    private(set) var processorLines: [[LinePoint]] = []
    private(set) var graphicsLines: [[LinePoint]] = []
    private(set) var paused: [Paused] = []
    var questions: [Question] { ResourceMonitorCore.questions(paused) }
    /// What went wrong last, in words for the user.
    private(set) var problem: String?
    /// What was told, for those who do not get notifications.
    private(set) var warning: String?
    /// These are being ended: another answer would come too late.
    private(set) var ending: Set<Question.ID> = []
    /// The menu bar has no room for the icon.
    private(set) var iconIsMissing = false
    var guards: Bool = UserDefaults.standard.object(forKey: "guards") as? Bool ?? true {
        didSet { UserDefaults.standard.set(guards, forKey: "guards") }
    }
    /// Zero: they are never deleted.
    static let choicesOfHours = [1, 6, 12, 24, 0]
    /// How long the records are kept. The chart follows at once, and the older ones go with the next minute: a wrong click
    /// can still be taken back.
    var keptHours: Int = Monitor.savedHours {
        didSet {
            UserDefaults.standard.set(keptHours, forKey: "keptHours")
            (history.kept, history.archives) = (Double(shownHours) * 3600, keptHours == 0)
            showMinutes()
        }
    }
    /// What the chart shows, and what is held in memory.
    var shownHours: Int { Self.shown(keptHours) }
    private static func shown(_ hours: Int) -> Int { hours == 0 ? 24 : hours }
    private static var savedHours: Int {
        let saved = UserDefaults.standard.object(forKey: "keptHours") as? Int
        return saved.flatMap { choicesOfHours.contains($0) ? $0 : nil } ?? 6
    }
    var hasArchived: Bool { !history.archived.isEmpty }
    let folder: URL

    /// The user agreed to it.
    func deleteArchived() {
        do { try history.deleteArchived() } catch { problem = "更早的紀錄沒有全部刪除：\(error.localizedDescription)" }
    }
    private(set) var startsAtLogin = SMAppService.mainApp.status == .enabled

    /// Shows the window, as there is something to decide or to know.
    @ObservationIgnored var asks: () -> Void = {}
    @ObservationIgnored var showsSettings: () -> Void = {}
    @ObservationIgnored private var icon = IconPlace()
    @ObservationIgnored private let sampler = Sampler()
    @ObservationIgnored private let watch = MemoryWatch()
    @ObservationIgnored private let notices = Notices()
    @ObservationIgnored private var history: History
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private var window: Task<Void, Never>?
    /// The window of the menu bar and the other one can be open together.
    @ObservationIgnored private var viewers = 0
    @ObservationIgnored private let pausedFile: URL

    init(folder: URL = .homeDirectory.appending(path: ".config/mac-resource-monitor")) {
        self.folder = folder
        history = History(folder.appending(path: "history.jsonl"), kept: Double(Self.shown(Self.savedHours)) * 3600, archives: Self.savedHours == 0, now: Date())
        pausedFile = folder.appending(path: "paused.json")
        minutes = history.minutes
        // Those that ran on or ended while this app was not there need no decision.
        let stopped = Set(Machine.programs().filter(\.stopped).map { "\($0.id) \($0.started)" })
        paused = Paused.load(pausedFile).filter { stopped.contains("\($0.id) \($0.started)") }
        notices.answer = { [weak self] id, run in
            guard let self, let one = questions.first(where: { $0.id == id }) else { return }
            if run { resume(one) } else { end(one) }
        }
        notices.end = { [weak self] id, started in self?.end(id, started: started) }
        start()
    }

    private func showMinutes() {
        let first = Date() - history.kept
        minutes = history.minutes.filter { $0.time >= first }
    }

    /// Only while somebody looks.
    func smooth() {
        guard viewers > 0 else { return }
        let bandwidth = Look.shared.smoothing
        memoryLines = smoothLines(minutes, of: \.held)
        processorLines = pulseLines(minutes, bandwidth: bandwidth, pulse: \.processorPulse) { $0.cores / Double(Machine.cores) }
        graphicsLines = pulseLines(minutes, bandwidth: bandwidth, pulse: \.graphicsPulse, mean: \.graphics)
    }

    private func start() {
        let pulse = sampler.pulse
        tasks = [
            Task.detached(priority: .utility) {
                while !Task.isCancelled {
                    await pulse.beat()
                    try? await Task.sleep(for: .seconds(Pulse.seconds), tolerance: .seconds(0.05))
                }
            },
            every(5, tolerance: 1) { monitor in
                let part = await monitor.sampler.busyPart()
                let percent = part.map { Int(($0 * 100).rounded()) }
                if percent != monitor.percent { monitor.percent = percent }
                let graphics = Machine.graphicsPart().map { Int(($0 * 100).rounded()) }
                if graphics != monitor.graphicsPercent { monitor.graphicsPercent = graphics }
                let step = 107_374_182.4, memory = Machine.memory().map { Memory(total: $0.total, held: ($0.held / step).rounded() * step) }
                if memory != monitor.memory { monitor.memory = memory }
                monitor.lookForIcon()
            },
            every(60, tolerance: 5) { monitor in
                guard let minute = await monitor.sampler.readMinute() else { return }
                do { try monitor.history.add(minute) } catch { monitor.problem = "用量紀錄寫不進去：\(error.localizedDescription)" }
                monitor.showMinutes()
            },
            every(1, tolerance: 0.1) { monitor in
                guard monitor.guards else { return }
                for one in await monitor.watch.watchMemory() { monitor.take(one) }
            },
        ]
    }

    private func every(_ seconds: Double, tolerance: Double, _ work: @escaping @MainActor (Monitor) async -> Void) -> Task<Void, Never> {
        Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await work(self)
                try? await Task.sleep(for: .seconds(seconds), tolerance: .seconds(tolerance))
            }
        }
    }

    // MARK: The window

    func opened() {
        viewers += 1
        guard viewers == 1 else { return }
        smooth()
        window = Task { [weak self, sampler] in
            await sampler.startDetail()
            // A short first step, so that the numbers of now come soon.
            var pause = 0.7
            while !Task.isCancelled {
                if let detail = await sampler.readDetail(), !Task.isCancelled { self?.detail = detail }
                try? await Task.sleep(for: .seconds(pause))
                pause = 2
            }
        }
    }

    func closed() {
        viewers -= 1
        guard viewers == 0 else { return }
        window?.cancel()
        window = nil
        detail = nil
        (memoryLines, processorLines, graphicsLines) = ([], [], [])
        problem = nil
        warning = nil
    }

    /// Not while the screen is locked or asleep.
    private static var screenIsSeen: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return !NSScreen.screens.isEmpty && CGDisplayIsAsleep(CGMainDisplayID()) == 0 && session?["CGSSessionScreenIsLocked"] as? Bool != true
    }

    private func lookForIcon() {
        // `isVisible` of a status item only says that the app wants it. Without a place, its window is on no screen.
        let windows = NSApp.windows.filter { $0.className == "NSStatusBarWindow" }
        let placed = windows.isEmpty || !Self.screenIsSeen ? nil : windows.contains { $0.screen != nil }
        let key = "toldOfIcon", told = UserDefaults.standard.bool(forKey: key)
        let tells = icon.see(placed: placed, told: told)
        if icon.isMissing != iconIsMissing { iconIsMissing = icon.isMissing }
        if icon.isPlaced, told { UserDefaults.standard.set(false, forKey: key) }
        if tells {
            UserDefaults.standard.set(true, forKey: key)
            asks()
        }
    }

    func setStartsAtLogin(_ on: Bool) {
        problem = nil
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            problem = "登入時啟動的設定沒有改成：\(error.localizedDescription)"
        }
        // Turned off there, an app cannot turn it on by itself.
        if on, SMAppService.mainApp.status == .requiresApproval {
            problem = "macOS 不允許這個 App 在登入時啟動。請在「系統設定」的「登入項目」把它打開。"
            SMAppService.openSystemSettingsLoginItems()
        }
        readStartsAtLogin()
    }

    func readStartsAtLogin() { startsAtLogin = SMAppService.mainApp.status == .enabled }

    // MARK: Paused programs

    private func take(_ judged: MemoryWatch.Judged) {
        guard !judged.paused.isEmpty else {
            warning = notices.tell(judged)
            // Hardly any is left: this must be seen also when notifications are off.
            if judged.verdict == .short { asks() }
            return
        }
        let root: Program? = if case .together(let job) = judged.verdict { job.root } else { nil }
        let new = judged.paused.map { Paused($0, origin: judged.origin, time: Date(), job: root) }
        paused += new
        savePaused()
        asks()
        if let question = questions.first(where: { $0.members.contains(new[0]) }) { notices.tell(of: question) }
    }

    func resume(_ question: Question) {
        guard !ending.contains(question.id) else { return }
        Task {
            await watch.allow(question)
            let still = question.members.filter { !Signals.resume($0.id, started: $0.started) && Machine.same($0.id, started: $0.started) }
            remove(question, but: still)
            if !still.isEmpty { problem = "「\(question.name)」沒有全部繼續執行。" }
        }
    }

    func end(_ question: Question) {
        guard ending.insert(question.id).inserted else { return }
        Task {
            // At once: each has two seconds to end by itself.
            let still = await withTaskGroup(of: Paused?.self, returning: [Paused].self) { group in
                for one in question.members { group.addTask { await Signals.end(one.id, started: one.started) ? nil : one } }
                var still: [Paused] = []
                for await one in group { if let one { still.append(one) } }
                return still
            }
            remove(question, but: still)
            if !still.isEmpty { problem = "「\(question.name)」沒有全部結束。" }
            ending.remove(question.id)
        }
    }

    private func end(_ id: Int32, started: UInt64) {
        Task { if await !Signals.end(id, started: started) { problem = "程序 \(id) 沒有結束。" } }
    }

    private func remove(_ question: Question, but still: [Paused]) {
        paused.removeAll { question.members.contains($0) && !still.contains($0) }
        if !questions.contains(where: { $0.id == question.id }) { notices.withdraw(question.id) }
        savePaused()
    }

    private func savePaused() {
        do { try Paused.save(paused, to: pausedFile) } catch { problem = "暫停清單寫不進去：\(error.localizedDescription)" }
    }
}
