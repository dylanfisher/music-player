import Foundation

/// Two figures of flicker over a run of rendered frames (ADR 0402), which tell the strobe's two
/// kinds apart: the whole frame's light pumping, and single particles blinking. Each takes out
/// what changes slower than about 4 Hz, so a swell, a fade or the camera's move reads low.
enum LightFlicker {
    /// The window a frame's slow light is the mean over, centred on it: a change faster than
    /// about 1 / `slowSeconds` is fast.
    static let slowSeconds = 0.25
    /// A cell blinks when its light, the whole frame's part taken out, rises over its least
    /// within `slowSeconds / 2` before and after by this share of the higher of the two, and by
    /// `blinkFloor` at least, at a frame brighter than the one before and no darker than the
    /// one after.
    static let blinkRise: Float = 0.5
    static let blinkFloor: Float = 0.01

    /// The whole frame's flicker of frames whose mean light is `light`, `framesPerSecond` apart:
    /// the frame-to-frame change of the light less its centred mean over `slowSeconds`, summed
    /// over a second, as a share of the mean light. A frame that doubles and halves its light
    /// ten times a second reads over 10; a slow swell reads near 0. 0 for a run too
    /// short or black.
    static func wholeFrame(_ light: [Float], framesPerSecond: Double) -> Double {
        let half = halfWindow(framesPerSecond)
        guard light.count > 2 * half + 1 else { return 0 }
        let slow = centredMean(light, half: half)
        let mean = Double(light.reduce(0, +)) / Double(light.count)
        guard mean > 0 else { return 0 }
        var change = 0.0
        for t in (half + 1)..<(light.count - half) {
            let now = Double(light[t] - slow[t])
            let before = Double(light[t - 1] - slow[t - 1])
            change += abs(now - before)
        }
        let seconds = Double(light.count - 2 * half - 1) / framesPerSecond
        return change / seconds / mean
    }

    /// The single particles' flicker of `grids`, `framesPerSecond` apart: how often a cell of
    /// the light grid turns on and off within `slowSeconds`, a second, as a share of the
    /// grid's cells, each cell's light first divided by its frame's mean light over that
    /// frame's slow mean, so the whole frame's pumping is taken out. A grid whose cells each
    /// blink once a second reads 1; a whole frame pulsing, or a slow swell, near 0.
    static func cellBlinks(_ grids: [LightGrid], framesPerSecond: Double) -> Double {
        let half = halfWindow(framesPerSecond)
        guard grids.count > 2 * half, let cells = grids.first?.luminance.count, cells > 0 else {
            return 0
        }
        let light = grids.map(\.mean)
        let slow = centredMean(light, half: half)
        let gain = zip(light, slow).map { $1 > 0 ? $0 / $1 : 1 }
        var blinks = 0
        var cell = [Float](repeating: 0, count: grids.count)
        for index in 0..<cells {
            for t in grids.indices {
                cell[t] = gain[t] > 0 ? grids[t].luminance[index] / gain[t] : 0
            }
            for t in half..<(grids.count - half) {
                let now = cell[t]
                let before = cell[(t - half)..<t]
                let after = cell[(t + 1)...(t + half)]
                // Counted once, at the frame where it turns: a blink held two frames counts at
                // its first.
                guard now > cell[t - 1], now >= cell[t + 1] else { continue }
                let low = max(before.min()!, after.min()!)
                let rise = now - low
                if rise >= blinkFloor, rise >= blinkRise * low { blinks += 1 }
            }
        }
        let seconds = Double(grids.count - 2 * half) / framesPerSecond
        return Double(blinks) / Double(cells) / seconds
    }

    /// Half the slow window in frames, at least 1.
    static func halfWindow(_ framesPerSecond: Double) -> Int {
        max(Int((slowSeconds * framesPerSecond / 2).rounded()), 1)
    }

    /// The mean of `values` over `half` on each side of each, fewer at the ends.
    static func centredMean(_ values: [Float], half: Int) -> [Float] {
        values.indices.map { t in
            let span = values[max(t - half, 0)...min(t + half, values.count - 1)]
            return span.reduce(0, +) / Float(span.count)
        }
    }
}
