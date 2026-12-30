import Testing
@testable import ResourceMonitorCore

@Suite struct ResidentDetectionTests {
    private let session = Program(id: 10, parent: 1, path: "/opt/claude", age: 12_000, started: 1)

    private func copy(_ id: Int32, age: Double, parent: Int32 = 10, path: String = "/opt/node") -> Program {
        Program(id: id, parent: parent, path: path, used: 0, memory: 5, age: age, started: UInt64(id))
    }

    // spectra-scenario: resident-programs / one waiting process per command
    @Test func `Waiting for separate commands does not make a duplicate server`() {
        let programs = [session, copy(11, age: 8_000), copy(12, age: 700), copy(13, age: 1_200)]
        let result = Residents(programs) { _ in ["node", "watch.js"] }
        #expect(result.findings.isEmpty)
    }

    @Test func `An explicit hook is excluded even when its launcher leads to an identical worker`() {
        let programs = [session, copy(11, age: 800, path: "/bin/bash"), copy(12, age: 801, path: "/bin/bash"),
                        copy(13, age: 799, parent: 11), copy(14, age: 799, parent: 12)]
        let result = Residents(programs) { id in
            id < 13 ? ["bash", "/opt/plugin/hooks/wait.sh"] : ["node", "worker.js"]
        }
        #expect(result.findings.isEmpty)
        #expect(result.servers.isEmpty)
        let inner = Residents(programs) { id in
            id < 13 ? ["bash", "starter.sh"] : ["node", "hooks/wait.js"]
        }
        #expect(inner.findings.isEmpty)
    }

    // spectra-scenario: resident-programs / mixed launch times
    @Test func `Only copies with a peer in their session count, regardless of input order`() throws {
        let second = Program(id: 20, parent: 1, path: "/opt/claude", started: 2)
        let list = [session, second, copy(11, age: 9_000), copy(12, age: 1_207), copy(13, age: 600),
                    copy(14, age: 1_200), copy(15, age: 1_208), copy(21, age: 1_200, parent: 20), copy(22, age: 700, parent: 20)]
        let result = Residents(list) { _ in ["node", "server.js", "--quiet"] }
        let finding = try #require(result.findings.first)
        #expect(finding.kind == .twice(sessions: 1))
        #expect(finding.ids == [12, 14, 15])
        #expect(finding.memory == 15)
        #expect(finding.measured(list, before: list, seconds: 2).memory == 15)
    }

    @Test func `The ten minute and thirty second boundaries are inclusive and arguments must match`() {
        func scan(_ age: Double, _ other: Double, different: Bool = false) -> [Residents.Finding] {
            Residents([session, copy(11, age: age), copy(12, age: other)]) { id in
                ["node", "server.js", different && id == 12 ? "other" : "quiet"]
            }.findings
        }
        #expect(scan(600, 630).count == 1)
        #expect(scan(599, 600).isEmpty)
        #expect(scan(600, 630.1).isEmpty)
        #expect(scan(600, 607, different: true).isEmpty)
    }

    @Test func `A lone live server still identifies a matching orphan`() {
        let list = [session, copy(11, age: 600), copy(12, age: 9_000, parent: 1)]
        let result = Residents(list) { _ in ["node", "/opt/webhooks/server.js", "--output", "hooks/log"] }
        #expect(result.findings.map(\.kind) == [.left])
        #expect(result.findings.first?.ids == [12])
        #expect(result.needsRefresh([session, list[2]]))
        #expect(!result.needsRefresh(list))
    }

    @Test func `Discard cached evidence when a copy exits, moves or changes owners`() {
        let one = copy(11, age: 700), two = copy(12, age: 707)
        let list = [session, one, two]
        let result = Residents(list) { _ in ["node", "server.js"] }
        #expect(!result.needsRefresh(list))
        #expect(result.needsRefresh([session, one]))
        var other = two
        other.started += 1
        #expect(result.needsRefresh([session, one, other]))
        other = two
        other.parent = 1
        #expect(result.needsRefresh([session, one, other]))
    }

    @Test func `A copy whose session was replaced under the same number is looked for again`() {
        let list = [session, copy(11, age: 700), copy(12, age: 707)]
        let result = Residents(list) { _ in ["node", "server.js"] }
        #expect(result.findings.count == 1)
        var other = session
        other.started += 1
        #expect(result.needsRefresh([other, list[1], list[2]]))
    }

    @Test func `A script that starts its server with a shell command is still a server`() {
        let programs = [session, copy(11, age: 800, path: "/bin/bash"), copy(12, age: 801, path: "/bin/bash"),
                        copy(13, age: 799, parent: 11, path: "/bin/sh"), copy(14, age: 800, parent: 12, path: "/bin/sh")]
        let result = Residents(programs) { $0 < 13 ? ["bash", "run.sh"] : ["sh", "-c", "serve"] }
        #expect(result.findings.first?.ids == [11, 12])
    }

    @Test func `A program that lies in a folder of hooks is excluded`() {
        let programs = [session, copy(11, age: 700, path: "/opt/plugin/hooks/wait"), copy(12, age: 707, path: "/opt/plugin/hooks/wait")]
        #expect(Residents(programs) { _ in ["wait"] }.findings.isEmpty)
    }
}
