import Testing
@testable import ResourceMonitorCore

@Suite struct UsageListTests {
    private func app(_ name: String, cpu: Double = 0, gpu: Double = 0, ram: Double = 0) -> Usage {
        Usage(kind: .app, name: name, cores: cpu, memory: ram, graphics: gpu, programs: 1)
    }

    // spectra-scenario: usage-groups / a quiet app holds memory
    @Test func `Print uses all three thresholds including the boundary and keeps quiet sessions`() {
        let small = app("small", cpu: 0.049, gpu: 0.0099, ram: 0.499)
        let session = Usage(kind: .claudeCode, name: "Claude Code", cores: 0, memory: 0, programs: 1)
        let busy = (1...8).map { app("App \($0)", cpu: 1) }
        let all = busy + [app("CPU", cpu: 0.05), app("GPU", gpu: 0.01), app("RAM", ram: 0.5), small, session]
        let printed = all.filter { $0.isPrintable(memory: 100) }
        #expect(printed.count == 12)
        #expect(printed.suffix(4).map(\.name) == ["CPU", "GPU", "RAM", "Claude Code"])
        let visible = ranked(all, by: .mixed, cores: 10, memory: 100, limit: all.count).shown
        #expect(Set(visible.map(\.id)) == Set(printed.dropLast().map(\.id)))
        #expect(!app("RAM", ram: 0.5).isPrintable(memory: 200))
    }

    // spectra-scenario: usage-groups / expanding other
    @Test func `The largest of 357 hidden groups comes first even below the cutoff`() {
        let shown = (1...8).map { app("Large \($0)", ram: 1) }
        let small = (1...354).map { app("Small \($0)", ram: 0.001) }
        let rest = small + [app("Zoom", ram: 0.49), app("Worker", cpu: 0.049), app("Film", gpu: 0.0099)]
        for (order, first) in [(Order.memory, "Zoom"), (.cores, "Worker"), (.graphics, "Film"), (.mixed, "Film")] {
            let top = ranked(rest, by: order, cores: 10, memory: 100, limit: 10, includingSmall: true)
            #expect(top.shown.first?.name == first)
            #expect(top.shown.count == 10 && top.rest.count == 347)
            // Ten more go below the same ten, and nothing is lost at the end.
            let more = ranked(rest, by: order, cores: 10, memory: 100, limit: 20, includingSmall: true)
            #expect(Array(more.shown.prefix(10)) == top.shown && Array(more.shown.dropFirst(10)) == Array(top.rest.prefix(10)))
            let all = ranked(rest, by: order, cores: 10, memory: 100, limit: 360, includingSmall: true)
            #expect(all.shown == top.shown + top.rest && all.rest.isEmpty)
        }
        let list = ranked(shown + rest, by: .mixed, cores: 10, memory: 100, limit: 8)
        #expect(Set(list.shown.map(\.id)) == Set(shown.map(\.id)))
        #expect(Set(list.rest.map(\.id)) == Set(rest.map(\.id)))
    }

    @Test func `Overflow and tiny values compete in the expanded list only`() {
        let all = [app("Busy", cpu: 3), app("Large", ram: 0.5), app("Film", gpu: 0.009)]
        let list = ranked(all, by: .mixed, cores: 10, memory: 100, limit: 1)
        #expect(list.shown.map(\.name) == ["Busy"])
        let more = ranked(list.rest, by: .mixed, cores: 10, memory: 100, limit: 5, includingSmall: true)
        #expect(more.shown.map(\.name) == ["Film", "Large"])
        #expect(more.rest.isEmpty)
    }

    @Test func `Folders stay distinct and stable when a column is idle`() {
        let folders = ["/work/b/api", "/work/a/api"].map {
            Usage(kind: .session, name: "api", cores: 0, memory: 0, programs: 1, place: $0)
        }
        let list = ranked(folders, by: .graphics, cores: 10, memory: 100, limit: 6)
        #expect(list.shown.isEmpty)
        let more = ranked(list.rest, by: .graphics, cores: 10, memory: 100, limit: 5, includingSmall: true)
        #expect(more.shown.map(\.place) == ["/work/a/api", "/work/b/api"])
    }

    @Test func `An idle GPU column breaks ties by activity and follows the next sample`() {
        func first(_ ram: Double) -> String? {
            let list = [app("Browser", ram: ram), app("Editor", cpu: 2)]
            return ranked(list, by: .graphics, cores: 10, memory: 100, limit: 1, includingSmall: true).shown.first?.name
        }
        #expect(first(10) == "Editor")
        #expect(first(30) == "Browser")
    }
}
