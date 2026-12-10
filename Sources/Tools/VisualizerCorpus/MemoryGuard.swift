import Darwin
import Foundation

/// The renders' memory bound (ADR 0273): a render that grows past it stops with an error
/// rather than taking the Mac down. A corpus render once grew to 46.7 GB on a 48 GB Mac,
/// keeping each frame's autoreleased Metal objects for a whole test, and the kernel panicked.
/// `check` samples the process's resident memory every `everySeconds`, keeps the peak and
/// appends each sample to `log` when there is one.
final class MemoryGuard {
    static let boundBytes: UInt64 = 8 << 30
    static let everySeconds = 2.0

    let bound: UInt64
    private let log: FileHandle?
    private let started = Date()
    private var lastCheck = -Double.infinity
    private(set) var peak: UInt64 = 0

    init(bound: UInt64 = MemoryGuard.boundBytes, log url: URL? = nil) throws {
        self.bound = bound
        if let url {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: url.path) {
                try Data("seconds\tresident MB\tnote\n".utf8).write(to: url)
            }
            log = try FileHandle(forWritingTo: url)
            try log?.seekToEnd()
        } else {
            log = nil
        }
    }

    deinit { try? log?.close() }  // closing a log file already written

    /// The process's resident memory, in bytes.
    static func resident() throws -> UInt64 {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard status == KERN_SUCCESS else {
            throw CorpusError.badRender("task_info failed: \(status)")
        }
        return info.resident_size
    }

    /// Throws if `resident` is over `bound`.
    static func check(resident: UInt64, bound: UInt64, note: String) throws {
        guard resident <= bound else {
            throw CorpusError.badRender(
                "resident memory \(resident >> 20) MB is over the render's bound of "
                    + "\(bound >> 20) MB, at \(note)")
        }
    }

    /// Samples and checks, at most every `everySeconds` unless `force`d.
    func check(_ note: @autoclosure () -> String, force: Bool = false) throws {
        let now = Date().timeIntervalSince(started)
        guard force || now - lastCheck >= Self.everySeconds else { return }
        lastCheck = now
        let resident = try Self.resident()
        peak = max(peak, resident)
        try log?.write(
            contentsOf: Data(
                String(format: "%.1f\t%llu\t%@\n", now, resident >> 20, note()).utf8))
        try Self.check(resident: resident, bound: bound, note: note())
    }
}
