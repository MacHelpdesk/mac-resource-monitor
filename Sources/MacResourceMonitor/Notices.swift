import AppKit
import ResourceMonitorCore
import UserNotifications

/// Tells the user of a program that uses up the memory, and brings the answer back. This comes on top of the window: a
/// notification can be off or silenced.
@MainActor
final class Notices: NSObject, UNUserNotificationCenterDelegate {
    /// By the name of the question.
    var answer: (Question.ID, _ run: Bool) -> Void = { _, _ in }
    var end: (Int32, UInt64) -> Void = { _, _ in }
    /// Notifications need an app; without one, as in a test, the system ends the program that asks for them.
    private let center = Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()

    override init() {
        super.init()
        center?.delegate = self
        let run = UNNotificationAction(identifier: "run", title: "繼續執行"), end = UNNotificationAction(identifier: "end", title: "結束", options: .destructive)
        center?.setNotificationCategories([
            UNNotificationCategory(identifier: "paused", actions: [run, end], intentIdentifiers: []),
            UNNotificationCategory(identifier: "large", actions: [end], intentIdentifiers: []),
            UNNotificationCategory(identifier: "told", actions: [], intentIdentifiers: []),
        ])
        Task { _ = try? await center?.requestAuthorization(options: [.alert, .sound]) }
    }

    /// Tells of what was paused, which the window asks about.
    func tell(of question: Question) {
        let title = "已暫停「\(question.name)」，RAM 快用完了"
        let body = "佔用 \(Words.size(question.memory))，來自 \(question.origin)。佔用的 RAM 要結束才會釋放。選「繼續執行」之後，不會再暫停。"
        Task { _ = await send(title, body, "paused", question.id, ["question": question.id]) }
    }

    /// Tells that hardly any memory is left. Gives back what it said.
    private func tellShort(_ judged: MemoryWatch.Judged) -> String {
        let title = "RAM 只剩 \(Words.size(judged.left))"
        let body = "找不到是哪一個程式造成的，所以沒有暫停任何程式。佔最多的是 \(judged.largest.map { "\($0.name)（\(Words.size($0.memory))）" }.joined(separator: "、"))。"
        Task { _ = await send(title, body, "told", "short", [:]) }
        return "\(title)。\(body)"
    }

    /// Tells of a program that goes on. Gives back what it said.
    func tell(_ judged: MemoryWatch.Judged) -> String {
        let program: Program, isRunaway: Bool
        switch judged.verdict {
        case .runaway(let one): (program, isRunaway) = (one, true)
        case .large(let one): (program, isRunaway) = (one, false)
        // Nothing of the job could be paused: its largest is told of.
        case .together(let job): (program, isRunaway) = (job.members[0], true)
        case .short: return tellShort(judged)
        }
        let size = Words.size(program.memory ?? 0), title: String, body: String
        if isRunaway {
            title = "「\(program.name)」快用完 RAM 了"
            body = "佔用 \(size)，來自 \(judged.origin)。它不能暫停，還在執行。"
        } else {
            title = "「\(program.name)」佔用 \(size)，RAM 剩下不多"
            body = "來自 \(judged.origin)。它沒有繼續快速增加，所以沒有暫停。"
        }
        let info: [String: Any] = ["id": Int(program.id), "started": String(program.started)]
        Task { _ = await send(title, body, program.canBeEnded ? "large" : "told", "\(program.id) \(program.started)", info) }
        return "\(title)。\(body)"
    }

    private func send(_ title: String, _ body: String, _ category: String, _ name: String, _ info: [String: Any]) async -> Bool {
        guard let center, await center.notificationSettings().authorizationStatus == .authorized else { return false }
        let content = UNMutableNotificationContent()
        (content.title, content.body, content.sound, content.categoryIdentifier) = (title, body, .default, category)
        content.userInfo = info
        return (try? await center.add(UNNotificationRequest(identifier: name, content: content, trigger: nil))) != nil
    }

    func withdraw(_ question: Question.ID) { center?.removeDeliveredNotifications(withIdentifiers: [question]) }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo, action = response.actionIdentifier
        let id = info["id"] as? Int, started = (info["started"] as? String).flatMap(UInt64.init)
        // One of 0.1 names the program and not the question, which then has the same name.
        let isPaused = response.notification.request.content.categoryIdentifier == "paused"
        if let question = info["question"] as? String ?? (isPaused ? "\(id ?? 0) \(started ?? 0)" : nil) {
            if action == "run" || action == "end" { await MainActor.run { answer(question, action == "run") } }
        } else if action == "end", let id, let started {
            await MainActor.run { end(Int32(id), started) }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
