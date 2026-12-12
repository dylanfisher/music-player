import Choreography
import Foundation

/// A rendered frame as the picture's figures read it (ADR 0273): a 64 by 36 grid of relative
/// luminance, each cell the mean of its pixels in linear light at headroom 1, with the shares of
/// the whole frame lit, near white in any channel, and near white in every channel (a flat white
/// or pastel, which a saturated hue isn't). The GPU reads it back from every frame of a full run.
struct LightGrid: Equatable {
    static let columns = 64
    static let rows = 36
    static let cells = columns * rows
    /// The relative luminance over which a pixel counts as lit, as the clip tests count it.
    static let litLuminance: Float = 0.02
    /// The light in every channel from which a lit pixel counts as washed out, a pastel or
    /// white with no channel dark, which a saturated hue at full isn't.
    static let pastelChannel: Float = 0.6
    /// The share of cells whose light the focus figure sums: the brightest tenth.
    static let focusShare = 0.1

    /// Each cell's relative luminance, rows from the top, `columns` a row.
    var luminance: [Float]
    var lit: Float
    var white: Float
    var lumaWhite: Float = 0

    /// The mean relative luminance of the frame.
    var mean: Float { luminance.reduce(0, +) / Float(max(luminance.count, 1)) }

    /// The share of the frame's light in its brightest tenth of cells: 1 when the light is all
    /// in a tenth of the frame, 0.1 when it's even, and 0 for a black frame.
    var focus: Float {
        let total = luminance.reduce(0, +)
        guard total > 0 else { return 0 }
        let top = Int((Double(luminance.count) * Self.focusShare).rounded(.up))
        return luminance.sorted(by: >).prefix(top).reduce(0, +) / total
    }

    /// The frame's focus figure (`FocusFigure`), its cells' luminance summed into the frame's 32
    /// by 18 cells, as the live count sums the particles; nil for a black frame.
    var focusFigure: FocusFigure? {
        FocusFigure.of(pooling: luminance, columns: Self.columns, rows: Self.rows)
    }

    /// The mean absolute change of each cell from `previous` to this frame.
    func change(from previous: LightGrid) -> Float {
        var sum: Float = 0
        for (a, b) in zip(luminance, previous.luminance) { sum += abs(a - b) }
        return sum / Float(max(luminance.count, 1))
    }
}
