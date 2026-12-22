import Analysis

/// A live value taken against the track's own range of it, where the map has one (ADR 0496,
/// ADR 0504): 0 at the track's low and 1 at its high, as far as that range is wide (`width`),
/// so a value that barely moves over the track keeps its fixed scale and its noise isn't
/// swung. How far it is taken eases in and out, as the range does from one map's to the next,
/// so a map arriving mid-track moves nothing at once. With no range the value is as it was,
/// bit for bit. Values in, values out.
struct CourseScale: Equatable {
    /// The width of the range from its low to its high over which a value is taken against it,
    /// from not at all to whole.
    static let width: ClosedRange<Float> = 0.05...0.3

    /// How far a value is taken against the range now, 0 to 1.
    private(set) var share: Float = 0
    /// The last range, kept while its share eases out.
    private(set) var range = LevelRange(low: 0, middle: 0.5, high: 1)

    /// How wide `range` is, 0 for one too narrow to read a value against to 1.
    static func wide(_ range: LevelRange) -> Float {
        TrackCharacter.smooth(range.high - range.low, width)
    }

    /// Eases by `ease` toward `next`, taken at most `weight` of the way; out with none.
    mutating func step(_ next: LevelRange?, weight: Float = 1, ease: Float) {
        let aim = next.map { weight * Self.wide($0) } ?? 0
        if let next {
            if share == 0 {
                range = next
            } else {
                range.low += (next.low - range.low) * ease
                range.middle += (next.middle - range.middle) * ease
                range.high += (next.high - range.high) * ease
            }
        }
        share += (aim - share) * ease
        if share < 1e-4 && aim == 0 { share = 0 }
    }

    /// `value` against the range, 0 at its low to 1 at its high.
    func against(_ value: Float) -> Float {
        min(max((value - range.low) / max(range.high - range.low, 1e-3), 0), 1)
    }

    /// `value` against the range with its middle at a half, for an answer that rests there.
    func centered(_ value: Float) -> Float {
        value < range.middle
            ? 0.5 * min(max((value - range.low) / max(range.middle - range.low, 1e-3), 0), 1)
            : 0.5 + 0.5
                * min(max((value - range.middle) / max(range.high - range.middle, 1e-3), 0), 1)
    }

    /// `value`, `share` of the way to `other`; `value` itself with no range.
    func mixed(_ value: Float, _ other: Float) -> Float {
        share > 0 ? value + share * (other - value) : value
    }
}
