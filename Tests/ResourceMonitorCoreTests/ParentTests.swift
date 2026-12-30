import Foundation
import Testing
@testable import ResourceMonitorCore

@Suite struct ParentTests {
    // spectra-scenario: usage-groups / an intermediate parent has a reused number
    @Test func `The start time is checked at each step, including the app above a helper's owner`() {
        func origin(app: UInt64, shell: UInt64) -> String {
            let programs = [
                Program(id: 10, parent: 1, path: "/Applications/Editor.app/Editor", started: app),
                Program(id: 11, parent: 10, path: "/bin/sh", started: shell),
                Program(id: 12, parent: 11, path: "/opt/tool", used: 1, started: 400),
                Program(id: 13, parent: 1, path: "/usr/libexec/helper", started: 400, responsible: 11),
            ]
            let origins = Origins(programs) { _ in nil }
            return origins.origin(programs[2]).name + " " + origins.origin(programs[3]).name
        }
        #expect(origin(app: 300, shell: 200) == "tool 系統")
        #expect(origin(app: 200, shell: 200) == "Editor Editor")
        #expect(origin(app: 300, shell: 0) == "Editor Editor")
        #expect(origin(app: 0, shell: 200) == "Editor Editor")
    }

    @Test func `An earlier process contributes no CPU to a later parent or leftover`() {
        let parent = Program(id: 10, parent: 1, path: "/opt/tool", used: 0, age: 700, started: 200)
        var child = Program(id: 11, parent: 10, path: "/opt/worker", used: 90, age: 800, started: 100)
        var later = parent
        later.ended = 100
        #expect(gains([parent, child], [later])[10] == 100)
        #expect(leftovers([parent, child], jobs: []).isEmpty)
        child.started = 200
        #expect(gains([parent, child], [later])[10] == 10)
        #expect(leftovers([parent, child], jobs: []).first?.used == 90)
    }

    @Test func `A new process with the same number starts its own CPU account`() {
        let old = Program(id: 10, parent: 9, path: "/opt/old", used: 8, ended: 3, started: 100)
        let new = Program(id: 10, parent: 1, path: "/opt/new", used: 2, ended: 1, started: 200)
        let parent = Program(id: 9, parent: 1, path: "/opt/shell", used: 0, started: 50)
        var later = parent
        later.ended = 13
        let result = gains([parent, old], [later, new])
        #expect(result[10] == 3)
        #expect(result[9] == 2)
    }

    @Test func `A later session cannot own an earlier server and a later server cannot own an earlier worker`() throws {
        let session = Program(id: 10, parent: 1, path: "/opt/claude", started: 200)
        let one = Program(id: 11, parent: 10, path: "/opt/server", memory: 1, age: 700, started: 250)
        var two = Program(id: 12, parent: 10, path: "/opt/server", memory: 2, age: 700, started: 100)
        let worker = Program(id: 13, parent: 11, path: "/opt/worker", memory: 100, started: 240)
        #expect(Residents([session, one, two]) { _ in ["server"] }.findings.isEmpty)
        two.started = 250
        let list = [session, one, two, worker]
        let finding = try #require(Residents(list) { _ in ["server"] }.findings.first)
        #expect(finding.memory == 3)
        #expect(finding.measured(list, before: [], seconds: 0).memory == 3)
    }

    // spectra-scenario: usage-groups / protection cannot cross a reused number
    @Test func `A later parent can neither group unrelated workers nor exempt them from protection`() {
        let gb = 1_073_741_824.0, start = Date(timeIntervalSinceReferenceDate: 0)
        let parent = Program(id: 20, parent: 1, path: "/opt/tool", used: 1, memory: 0, started: 300)
        func worker(_ id: Int32, _ size: Double) -> Program {
            Program(id: id, parent: 20, path: "/opt/worker", used: 1, memory: size * gb, started: 100)
        }
        let before = Memory(total: 128 * gb, held: 101 * gb), after = Memory(total: 128 * gb, held: 115 * gb)
        var guardOne = MemoryGuard()
        _ = guardOne.judge([parent, worker(21, 1), worker(22, 1)], before, now: start)
        #expect(guardOne.judge([parent, worker(21, 8), worker(22, 8)], after, now: start + 2).isEmpty)
        var guardTwo = MemoryGuard()
        _ = guardTwo.judge([parent, worker(21, 1)], before, now: start)
        guardTwo.allowJob(20, started: 300)
        let growing = worker(21, 15)
        #expect(guardTwo.judge([parent, growing], after, now: start + 2) == [.runaway(growing)])
    }

    // spectra-scenario: usage-groups / GPU counters change owners
    @Test func `A replacement cannot inherit a GPU sample from the previous process`() {
        let peer = Program(id: 11, parent: 1, path: "/opt/viewer", used: 0, started: 50)
        let before = Graphics(used: [10: 0.25, 11: 1]), after = Graphics(used: [10: 0.75, 11: 2])
        let parts = after.parts(since: before, seconds: 2)
        func sample(_ start: UInt64, previous: UInt64 = 100) -> Double? {
            let prior = Program(id: 10, parent: 1, path: "/opt/old", used: 0, started: previous)
            let new = Program(id: 10, parent: 1, path: "/opt/viewer", used: 0, started: start)
            let all = usages([prior, peer], [new, peer], seconds: 2, busy: 0, graphics: parts) { _ in nil }
            return all.first { $0.name == "viewer" }?.graphics
        }
        #expect(sample(200) == 0.5)
        #expect(sample(100) == 0.75)
        #expect(sample(0) == 0.75)
        #expect(sample(200, previous: 0) == 0.75)
        #expect(sample(200, previous: 200) == 0.75)
    }

    @Test func `A program that was not there before keeps its GPU sample`() {
        let new = Program(id: 10, parent: 1, path: "/opt/viewer", used: 0, started: 100)
        let all = usages([], [new], seconds: 2, busy: 0, graphics: [10: 0.5]) { _ in nil }
        #expect(all.first { $0.name == "viewer" }?.graphics == 0.5)
    }
}
