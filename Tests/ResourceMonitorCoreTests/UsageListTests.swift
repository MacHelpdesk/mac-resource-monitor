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
}
