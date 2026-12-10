import Foundation
import Testing

@testable import VisualizerCorpus

/// The renders' memory bound (ADR 0273): a render past it stops, and each sample is logged.
struct MemoryGuardTests {
    @Test func aRenderPastTheBoundStops() throws {
        try MemoryGuard.check(resident: 8 << 30, bound: MemoryGuard.boundBytes, note: "at it")
        #expect(throws: CorpusError.self) {
            try MemoryGuard.check(
                resident: (8 << 30) + 1, bound: MemoryGuard.boundBytes, note: "past it")
        }
    }

    @Test func theGuardReadsAndLogsThisProcesssMemory() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(
            "memory-guard-test-\(UUID().uuidString).tsv", isDirectory: false)
        defer { try? FileManager.default.removeItem(at: url) }  // a temporary file
        let resident = try MemoryGuard.resident()
        #expect(resident > 1 << 20)
        try MemoryGuard(log: url).check("first", force: true)
        #expect(throws: CorpusError.self) {
            try MemoryGuard(bound: resident / 2, log: url).check("second", force: true)
        }
        let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
        #expect(lines.count == 3)
        #expect(lines[2].hasSuffix("\tsecond"))
    }
}
