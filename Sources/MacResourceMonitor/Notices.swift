import AppKit
import ResourceMonitorCore
import UserNotifications

/// Tells the user of a program that uses up the memory, and brings the answer back. This comes on top of the window: a
/// notification can be off or silenced.
@MainActor
final class Notices: NSObject, UNUserNotificationCenterDelegate {
    var answer: (Int32, UInt64, _ run: Bool) -> Void = { _, _, _ in }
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

    /// Tells of a paused program, which the window asks about.
    func tell(of one: Paused) {
        let title = "已暫停「\(one.name)」，它快用完記憶體了"
        let body = "佔用 \(Words.size(one.memory))，來自 \(one.origin)。佔用的記憶體要結束它才會釋放。選「繼續執行」之後，不會再暫停它。"
        Task { _ = await send(title, body, "paused", one.id, one.started) }
    }

    /// Tells of a program that goes on. Gives back what it said.
    func tell(_ judged: MemoryWatch.Judged) -> String {
        let program = judged.verdict.program, size = Words.size(program.memory ?? 0)
        let title: String, body: String
        if case .runaway = judged.verdict {
            title = "「\(program.name)」快用完記憶體了"
            body = "佔用 \(size)，來自 \(judged.origin)。它不能暫停，還在執行。"
        } else {
            title = "「\(program.name)」佔用 \(size)，記憶體剩下不多"
            body = "來自 \(judged.origin)。它沒有繼續快速增加，所以沒有暫停。"
        }
        Task { _ = await send(title, body, program.canBeEnded ? "large" : "told", program.id, program.started) }
        return "\(title)。\(body)"
    }

    private func send(_ title: String, _ body: String, _ category: String, _ id: Int32, _ started: UInt64) async -> Bool {
        guard let center, await center.notificationSettings().authorizationStatus == .authorized else { return false }
        let content = UNMutableNotificationContent()
        (content.title, content.body, content.sound, content.categoryIdentifier) = (title, body, .default, category)
        content.userInfo = ["id": Int(id), "started": String(started)]
        return (try? await center.add(UNNotificationRequest(identifier: Self.name(id, started), content: content, trigger: nil))) != nil
    }

    func withdraw(_ one: Paused) { center?.removeDeliveredNotifications(withIdentifiers: [Self.name(one.id, one.started)]) }

    private static func name(_ id: Int32, _ started: UInt64) -> String { "\(id) \(started)" }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo, action = response.actionIdentifier
        let paused = response.notification.request.content.categoryIdentifier == "paused"
        guard let id = info["id"] as? Int, let started = (info["started"] as? String).flatMap(UInt64.init) else { return }
        await MainActor.run {
            switch action {
            case "run": answer(Int32(id), started, true)
            case "end": if paused { answer(Int32(id), started, false) } else { end(Int32(id), started) }
            default: break
            }
        }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
