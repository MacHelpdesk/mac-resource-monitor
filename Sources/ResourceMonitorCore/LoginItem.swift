import ServiceManagement

/// Whether the app opens at login, in words.
public func loginWords(_ status: SMAppService.Status) -> String {
    switch status {
    case .enabled: "開"
    case .notRegistered: "關"
    case .requiresApproval: "在系統設定裡被關掉"
    // macOS also answers this for an app that was never registered (#25).
    case .notFound: "關（登入項目裡沒有這個 App）"
    @unknown default: "不明"
    }
}
