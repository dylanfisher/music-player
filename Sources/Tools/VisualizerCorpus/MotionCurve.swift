import Foundation

/// The picture's motion over a run (ADR 0273): m(t), the mean absolute change of the light grid
/// from one frame to the next, and the frame's mean light, with what they say: how much of the
/// track the picture is stuck, its jumps that no cause explains, and how much of the mean
/// light's spectrum is flicker.
struct MotionCurve {
    /// m under this, in relative luminance a cell a frame at 60 frames a second, is a picture
    /// that doesn't move; for `stuckSeconds` or more, it's stuck.
    static let stuckMotion: Float = 1e-4
    static let stuckSeconds = 3.0
    /// A jump is m over this many times its median, and over `jumpFloor`, with no cause within
    /// `jumpSlack`.
    static let jumpOver: Float = 8
    static let jumpFloor: Float = 0.004
    static let jumpSlack = 0.1
    /// The flicker band and the window its spectrum is averaged over.
    static let flickerHz = 3.0...30.0
    static let spectrumSeconds = 2.0

    let framesPerSecond: Double
    /// m for each frame, 0 for the first, scaled to a 60-frame second so the floors hold at any
    /// frame rate; the mean light of each frame.
    private(set) var motion: [Float] = []
    private(set) var light: [Float] = []
    private var last: LightGrid?

    init(framesPerSecond: Double) {
        self.framesPerSecond = framesPerSecond
    }

    mutating func add(_ grid: LightGrid) {
        let scale = Float(framesPerSecond / 60)
        motion.append(last.map { grid.change(from: $0) * scale } ?? 0)
        light.append(grid.mean)
        last = grid
    }

    var seconds: Double { Double(motion.count) / framesPerSecond }

    static func median(_ values: [Float]) -> Float {
        guard !values.isEmpty else { return 0 }
        return values.sorted()[values.count / 2]
    }

    /// The share of the run in stretches of `stuckSeconds` or more with m under `stuckMotion`.
    var stuckShare: Double {
        let least = Int(Self.stuckSeconds * framesPerSecond)
        var stuck = 0
        var run = 0
        for m in motion.dropFirst() + [Float.infinity] {
            if m < Self.stuckMotion {
                run += 1
            } else {
                if run >= least { stuck += run }
                run = 0
            }
        }
        return Double(stuck) / Double(max(motion.count, 1))
    }

    /// The seconds of each jump: m far over its median with no cause near it. Frames within
    /// `jumpSlack` of each other are one jump.
    func jumps(causes: [Cause]) -> [Double] {
        let line = max(Self.median(motion) * Self.jumpOver, Self.jumpFloor)
        let edges = causes.flatMap { [$0.start, $0.end] }.sorted()
        var jumps: [Double] = []
        for (frame, m) in motion.enumerated() where frame > 0 && m > line {
            let at = Double(frame) / framesPerSecond
            if let last = jumps.last, at - last <= Self.jumpSlack { continue }
            let near = Self.nearest(edges, to: at).map { abs($0 - at) <= Self.jumpSlack } ?? false
            if !near { jumps.append(at) }
        }
        return jumps
    }

    /// The value of sorted `values` nearest `x`.
    static func nearest(_ values: [Double], to x: Double) -> Double? {
        guard !values.isEmpty else { return nil }
        var low = 0
        var high = values.count - 1
        while high - low > 1 {
            let mid = (low + high) / 2
            if values[mid] < x { low = mid } else { high = mid }
        }
        return abs(values[low] - x) <= abs(values[high] - x) ? values[low] : values[high]
    }

    /// The share of the mean light's power from 3 to 30 Hz (under the frame rate's Nyquist), of
    /// all its power past the lowest bin: Welch's average of Hann windows of `spectrumSeconds`,
    /// half overlapped.
    var flickerShare: Double {
        let width = Int(Self.spectrumSeconds * framesPerSecond)
        guard light.count >= width, width >= 4 else { return 0 }
        let window = (0..<width).map { 0.5 - 0.5 * cos(2 * Double.pi * Double($0) / Double(width)) }
        let bins = width / 2
        // The DFT's twiddles, once.
        let cosines = (0..<width).map { cos(2 * Double.pi * Double($0) / Double(width)) }
        let sines = (0..<width).map { sin(2 * Double.pi * Double($0) / Double(width)) }
        var power = [Double](repeating: 0, count: bins + 1)
        var start = 0
        while start + width <= light.count {
            let slice = light[start..<(start + width)].map(Double.init)
            let mean = slice.reduce(0, +) / Double(width)
            let x = zip(slice, window).map { ($0 - mean) * $1 }
            for bin in 1...bins {
                var re = 0.0
                var im = 0.0
                var k = 0
                for n in 0..<width {
                    re += x[n] * cosines[k]
                    im -= x[n] * sines[k]
                    k += bin
                    if k >= width { k -= width }
                }
                power[bin] += re * re + im * im
            }
            start += width / 2
        }
        let hz = framesPerSecond / Double(width)
        var band = 0.0
        var total = 0.0
        for bin in 1...bins {
            total += power[bin]
            if Self.flickerHz.contains(Double(bin) * hz) { band += power[bin] }
        }
        return total > 0 ? band / total : 0
    }
}
