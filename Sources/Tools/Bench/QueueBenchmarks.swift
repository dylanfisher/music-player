import AppKit
import Foundation
import Library
import Playback
import QueueView

/// How many track changes, and library refreshes, the queue benchmarks time.
private let trackChanges = 60

let queueBenchmarks = [
    Benchmark(
        name: "queue: track change with the whole library queued, panel open (p95)",
        budget: Budget(appleSilicon: 8, oldMac: 16, unit: .milliseconds)
    ) {
        let library = try scannedLibrary.get()
        let samples = try onMainActor {
            var (panel, window, state) = try openQueue(library)
            var samples: [Double] = []
            for step in 0..<trackChanges {
                state.currentIndex = state.queue.count / 2 + step
                samples.append(timed(window) { panel.show(state) })
            }
            return Array(samples.dropFirst())
        }
        return Measured(
            value: p95(samples),
            notes: ["\(samples.count) track changes, Next after Next; " + slowestNote(samples)])
    },
    Benchmark(
        name: "queue: library refresh with the whole library queued, panel open (p95)",
        budget: Budget(appleSilicon: 4, oldMac: 12, unit: .milliseconds)
    ) {
        let library = try scannedLibrary.get()
        let samples = try onMainActor {
            var (panel, window, state) = try openQueue(library)
            state.currentIndex = state.queue.count / 2
            panel.show(state)
            window.displayIfNeeded()
            let samples = (0..<trackChanges).map { _ in
                timed(window) { panel.libraryChanged() }
            }
            return Array(samples.dropFirst())
        }
        return Measured(
            value: p95(samples),
            notes: [
                "\(samples.count) refreshes with no tag changed, as a scan's every 2 s; "
                    + slowestNote(samples)
            ])
    },
]

/// The queue panel in a window as tall as the 2015 MacBook Pro's screen, at the panel's default
/// width, and a state queuing the whole library in artist order, nothing playing yet.
@MainActor private func openQueue(_ library: ScannedLibrary) throws -> (
    QueuePanel, NSWindow, PlaybackState
) {
    let index = try LibraryIndex(at: library.databaseURL)
    let ids = try index.trackIDs(sortedBy: .artist)
    let paths = try index.paths(ids: ids)
    var state = PlaybackState()
    state.queue = ids.compactMap { paths[$0] }.map {
        URL(fileURLWithPath: $0, isDirectory: false)
    }
    state.order = Array(state.queue.indices)
    let panel = QueuePanel(model: QueueModel { try index.track(path: $0) })
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 280, height: 800), styleMask: [.titled],
        backing: .buffered, defer: false)
    window.contentView = panel.view
    return (panel, window, state)
}

/// How long `change` takes to drawn in `window`, in milliseconds.
@MainActor private func timed(_ window: NSWindow, _ change: () -> Void) -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    change()
    window.displayIfNeeded()
    CATransaction.flush()
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
}
