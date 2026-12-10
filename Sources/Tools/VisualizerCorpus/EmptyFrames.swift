import Analysis
import Foundation

/// The empty-frame figures (ADR 0273, quality round 1): the share of a run's sampled frames
/// whose lit share is under `floor`, over the whole track and over the frames within
/// `afterStartSeconds` after a section starts (a drop is a section), where a black frame is the
/// worst kind.
struct EmptyFrames {
    /// The lit share under which a frame is empty: above the round-0 critics' near-black
    /// stills (06 at 195 s 0.000, 01 at 175 s 0.004, 16 at 34 s 0.005, 15 at 471 s 0.013).
    static let floor: Float = 0.015
    static let afterStartSeconds = 2.0

    /// The sections' starts after the track's own.
    let starts: [Double]
    private(set) var frames = 0
    private(set) var empty = 0
    private(set) var afterStart = 0
    private(set) var emptyAfterStart = 0

    init(map: SongMap?) {
        starts = (map?.sections ?? []).map(\.startSeconds).filter { $0 > 0 }
    }

    /// A sampled frame at `seconds` with `lit` share.
    mutating func add(lit: Float, seconds: Double) {
        let isEmpty = lit < Self.floor
        frames += 1
        if isEmpty { empty += 1 }
        if starts.contains(where: { seconds >= $0 && seconds < $0 + Self.afterStartSeconds }) {
            afterStart += 1
            if isEmpty { emptyAfterStart += 1 }
        }
    }

    /// The two figures, the second only when a frame fell after a start.
    var figures: [Scorecard.Figure: Double] {
        var figures: [Scorecard.Figure: Double] = [:]
        if frames > 0 { figures[.empty] = Double(empty) / Double(frames) }
        if afterStart > 0 {
            figures[.emptyAfterStart] = Double(emptyAfterStart) / Double(afterStart)
        }
        return figures
    }
}
