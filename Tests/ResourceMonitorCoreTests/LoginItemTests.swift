import ServiceManagement
import Testing
@testable import ResourceMonitorCore

@Suite struct LoginItemTests {
    // spectra-scenario: login-item / the state is printed / each answer of macOS
    @Test(arguments: [
        (SMAppService.Status.enabled, "開"),
        (.notRegistered, "關"),
        (.requiresApproval, "在系統設定裡被關掉"),
        (.notFound, "關（登入項目裡沒有這個 App）"),
    ])
    func `Each answer of macOS has its own words`(status: SMAppService.Status, words: String) {
        #expect(loginWords(status) == words)
    }

    // spectra-scenario: login-item / the state is printed / each answer of macOS
    @Test func `An answer that this version does not know is not shown as off`() throws {
        let later = try #require(SMAppService.Status(rawValue: 99))
        #expect(loginWords(later) == "不明")
    }
}
