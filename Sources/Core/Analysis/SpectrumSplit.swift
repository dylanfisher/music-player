import Foundation

/// Splits a run of magnitude spectra into their percussive and harmonic parts (ADR 0463), as
/// FitzGerald's median filters do: each bin's median over `harmonicSeconds` of frames is the
/// harmonic estimate, since a held note stands through most of them and a hit through few;
/// each frame's median over `percussiveHz` of bins is the percussive estimate, since a hit
/// spreads across the bins and a note's partials stand apart. Soft masks from the two
/// estimates share each bin's magnitude between the parts. The time median needs the frames
/// after the one it splits, so the parts are those of the frame `delayFrames` before the last
/// one added; a split of the newest frame (ADR 0481) takes the median over it and the frames
/// before it instead, with no delay, and hears a held note's first half window as percussive.
/// Values in, values out; its buffers are made once, so `add` allocates nothing.
final class SpectrumSplit {
    /// Whether the map's pass splits the spectra its trackers read: the drums the percussive
    /// part, the chroma the harmonic part. Off until it is measured on the corpus.
    static let inTheMap = false
    /// Longer than a drum's ring, so a hit stands in under half the frames around it, and
    /// shorter than a held note.
    static let harmonicSeconds = 0.4
    /// Wider than a held chord's partials, so they stand in under half the bins around each.
    static let percussiveHz = 700.0

    let bins: Int
    /// The frames the time median is over and the bins the frequency median is over, odd.
    let timeFrames: Int
    let frequencyBins: Int
    /// The parts lag the last frame added by this many frames, half the time median's span, or
    /// none for a split of the newest frame.
    let delayFrames: Int

    /// The parts of the frame `delayFrames` before the last one added; zeros until then.
    private(set) var percussive: [Float]
    private(set) var harmonic: [Float]
    /// The last `timeFrames` frames, a row each, and the row the next frame writes.
    private var history: [Float]
    private var next = 0
    /// Each bin's last `timeFrames` magnitudes, sorted, a row each.
    private var sortedByBin: [Float]
    private var window: [Float]

    /// A split of spectra of `bins` bins, `binHz` apart, a frame every `hopSeconds`, its time
    /// median over `seconds`; of the `newest` frame added, or of the frame in its middle.
    init(
        bins: Int, binHz: Double, hopSeconds: Double, seconds: Double = harmonicSeconds,
        newest: Bool = false
    ) {
        precondition(bins > 0 && binHz > 0 && hopSeconds > 0, "a split needs bins and a hop")
        self.bins = bins
        timeFrames = Self.odd(seconds / hopSeconds)
        delayFrames = newest ? 0 : timeFrames / 2
        frequencyBins = Self.odd(Self.percussiveHz / binHz)
        percussive = [Float](repeating: 0, count: bins)
        harmonic = [Float](repeating: 0, count: bins)
        history = [Float](repeating: 0, count: timeFrames * bins)
        sortedByBin = [Float](repeating: 0, count: bins * timeFrames)
        window = [Float](repeating: 0, count: frequencyBins)
    }

    /// The frames the time median is over, a frame every `hopSeconds`.
    static func frames(hopSeconds: Double) -> Int { odd(harmonicSeconds / hopSeconds) }

    /// The odd count nearest `count`, at least 3.
    private static func odd(_ count: Double) -> Int { max(3, Int(count.rounded()) | 1) }

    /// Adds the next frame's `magnitudes`, `bins` of them, and splits the frame
    /// `delayFrames` before it.
    func add(_ magnitudes: UnsafeBufferPointer<Float>) {
        precondition(magnitudes.count == bins, "a split's frames have \(bins) bins")
        let frames = timeFrames
        let middle = (next - delayFrames + frames) % frames
        history.withUnsafeMutableBufferPointer { history in
            sortedByBin.withUnsafeMutableBufferPointer { sorted in
                let row = history.baseAddress! + next * bins
                for bin in 0..<bins {
                    Self.replace(
                        row[bin], with: magnitudes[bin], in: sorted.baseAddress! + bin * frames,
                        count: frames)
                    row[bin] = magnitudes[bin]
                }
            }
        }
        next = (next + 1) % frames
        history.withUnsafeBufferPointer { history in
            sortedByBin.withUnsafeBufferPointer { sorted in
                window.withUnsafeMutableBufferPointer { window in
                    split(
                        history.baseAddress! + middle * bins, sorted: sorted.baseAddress!,
                        window: window.baseAddress!)
                }
            }
        }
    }

    /// Splits `frame` by its bins' time medians in `sorted` and its own median over
    /// `frequencyBins`, which slides along it in `window`.
    private func split(
        _ frame: UnsafePointer<Float>, sorted: UnsafePointer<Float>,
        window: UnsafeMutablePointer<Float>
    ) {
        let half = frequencyBins / 2
        // Past either end the bins reflect, so the lowest bins' median isn't pulled to 0.
        func value(_ bin: Int) -> Float {
            frame[min(max(bin < 0 ? -bin : bin < bins ? bin : 2 * (bins - 1) - bin, 0), bins - 1)]
        }
        for index in 0..<frequencyBins { window[index] = value(index - half) }
        sortInPlace(window, count: frequencyBins)
        for bin in 0..<bins {
            if bin > 0 {
                Self.replace(
                    value(bin - half - 1), with: value(bin + half), in: window,
                    count: frequencyBins)
            }
            let across = window[half]
            let along = sorted[bin * timeFrames + timeFrames / 2]
            // The Wiener mask: each estimate's square over the sum of both.
            let percussivePart = across * across
            let harmonicPart = along * along
            let total = percussivePart + harmonicPart
            // Both estimates 0 is silence or a lone bin: halved, so the parts still sum to it.
            let share = total > 0 ? harmonicPart / total : 0.5
            harmonic[bin] = share * frame[bin]
            percussive[bin] = (1 - share) * frame[bin]
        }
    }

    /// Replaces one `old` in the sorted `values` with `new`, keeping them sorted.
    private static func replace(
        _ old: Float, with new: Float, in values: UnsafeMutablePointer<Float>, count: Int
    ) {
        var low = 0
        var high = count
        while low < high {
            let mid = (low + high) / 2
            if values[mid] < old { low = mid + 1 } else { high = mid }
        }
        precondition(low < count && values[low] == old, "a split's sorted window lost a value")
        var place = low
        while place + 1 < count && values[place + 1] < new {
            values[place] = values[place + 1]
            place += 1
        }
        while place > 0 && values[place - 1] > new {
            values[place] = values[place - 1]
            place -= 1
        }
        values[place] = new
    }

    private func sortInPlace(_ values: UnsafeMutablePointer<Float>, count: Int) {
        for index in 1..<count {
            let value = values[index]
            var place = index
            while place > 0 && values[place - 1] > value {
                values[place] = values[place - 1]
                place -= 1
            }
            values[place] = value
        }
    }
}
