import Foundation

/// The rhythm under a section (ADR 0274): the low, mid and high peaks folded onto the bar's
/// 16ths, which names a few patterns by where their hits fall, and the offbeats' timing,
/// which gives the swing.
enum RhythmReader {
    /// The least peaks a bar, of all groups, for a section to have a beat.
    static let leastPeaksPerBar: Float = 2
    /// A step's share of its group's strongest that counts as a hit there, and as a ghost note.
    static let hitShare: Float = 0.15
    static let ghostShare: ClosedRange<Float> = 0.1...0.5
    /// The part of a beat, or of a half beat, an offbeat swung or straight falls in: past a
    /// triplet's 2/3, short of the next straight 16th at 3/4.
    static let offbeat = 0.4...0.72

    /// The peaks of each group, read once for the whole track, and the kicks and snares: the
    /// low and mid peaks less those the other drum makes.
    struct Peaks {
        var low: (times: [Double], strengths: [Float])
        var mid: (times: [Double], strengths: [Float])
        var high: (times: [Double], strengths: [Float])
        var kicks: (times: [Double], strengths: [Float])
        var snares: (times: [Double], strengths: [Float])

        init(_ input: DeepMapInput) {
            func read(_ flux: [Float]) -> (times: [Double], strengths: [Float]) {
                BeatGrid.peaks(
                    flux, firstSeconds: input.firstHopSeconds, hopSeconds: input.hopSeconds)
            }
            low = read(input.lowFlux)
            mid = read(input.midFlux)
            high = read(input.highFlux)
            kicks = BeatGrid.own(low, against: mid)
            snares = BeatGrid.own(mid, against: low)
        }
    }

    static func rhythm(
        from start: Double, to end: Double, peaks: Peaks, grid: BeatGrid?, bars: DeepMap.Bars?
    ) -> (rhythm: DeepMap.SectionReading.Rhythm, swing: Float, confidence: Float) {
        guard let grid, let bars else { return (.noPulse, 0, 0.6) }
        let gridStart = grid.firstSeconds
        let gridEnd = grid.seconds(ofBeat: grid.count - 1)
        let from = max(start, gridStart)
        let to = min(end, gridEnd)
        let barSeconds = grid.beatSeconds * Double(bars.beatsPerBar)
        let barCount = Float((to - from) / barSeconds)
        guard barCount >= 2 else { return (.noPulse, 0, 0.5) }
        let steps = bars.beatsPerBar * 4
        let downbeat = grid.seconds(ofBeat: bars.firstDownbeat)
        func fold(_ group: (times: [Double], strengths: [Float])) -> [Float] {
            var histogram = [Float](repeating: 0, count: steps)
            for (time, strength) in zip(group.times, group.strengths)
            where time >= from && time < to {
                let sixteenths = (time - downbeat) / grid.beatSeconds * 4
                var step = Int(sixteenths.rounded()) % steps
                if step < 0 { step += steps }
                histogram[step] += strength
            }
            return histogram.map { $0 / barCount }
        }
        // The bar is read from the beat with most kick over snare, where the downbeat is unsure.
        let kicks = fold(peaks.kicks)
        let snares = fold(peaks.snares)
        let lead = { (step: Int) in kicks[step] - snares[step] }
        let shift = stride(from: 0, to: steps, by: 4).max {
            lead($0) < lead($1) || (lead($0) == lead($1) && $0 > $1)
        }!
        func rotated(_ fold: [Float]) -> [Float] { (0..<steps).map { fold[($0 + shift) % steps] } }
        let kick = rotated(kicks)
        let snare = rotated(snares)
        let hat = rotated(fold(peaks.high))
        let inside = { (group: (times: [Double], strengths: [Float])) in
            Float(group.times.filter { $0 >= from && $0 < to }.count)
        }
        let perBar = (inside(peaks.low) + inside(peaks.mid) + inside(peaks.high)) / barCount
        let swing = swingOf(peaks: peaks, from: from, to: to, grid: grid)
        guard perBar >= leastPeaksPerBar else {
            return (.noPulse, 0, DeepMath.clamp(1 - perBar / leastPeaksPerBar))
        }
        guard steps == 16 else { return (.straight, swing.amount, 0.3) }
        let kickTop = max(kick.max() ?? 0, 1e-6)
        let snareTop = max(snare.max() ?? 0, 1e-6)
        let beats = [0, 4, 8, 12]
        let kickOn = beats.map { kick[$0] }.min()! / kickTop
        let kickOff =
            DeepMath.mean((0..<16).filter { !beats.contains($0) }.map { kick[$0] }) / kickTop
        let snareMass = max(snare.reduce(0, +), 1e-6)
        let backbeat = max(snare[4], snare[12])
        // Half time: the snare on the bar's third beat, not on its second and fourth.
        if snare[8] >= 1.5 * backbeat, snare[8] >= 0.5 * snareTop {
            return (
                .halfTime, swing.amount, DeepMath.clamp((snare[8] / max(backbeat, 1e-6) - 1) / 2)
            )
        }
        // Tresillo and dembow: the snare on the 3+3+2 places of each half bar.
        // Either half of the bar can hold its downbeat where nothing but the snare marks it.
        let tresilloShare = [0, 4].map { shift in
            [3, 6, 11, 14].reduce(Float(0)) { $0 + snare[($1 + shift) % 16] } / snareMass
        }.max()!
        if tresilloShare >= 0.6, backbeat < 0.5 * snareTop {
            return (.tresillo, swing.amount, DeepMath.clamp((tresilloShare - 0.5) * 3))
        }
        // A break: ghost notes, snares off the backbeat, most 16ths hit.
        let ghosts = snare.filter { ghostShare.contains($0 / snareTop) }.count
        let offBackbeat = 1 - (snare[4] + snare[12]) / snareMass
        let hitSteps = (0..<16).filter {
            kick[$0] / kickTop + snare[$0] / snareTop + hat[$0] / max(hat.max() ?? 0, 1e-6)
                >= 3 * hitShare
        }.count
        let breakSigns = [ghosts >= 4, offBackbeat >= 0.45, hitSteps >= 12].filter { $0 }.count
        if breakSigns >= 2, kickOn < 0.5 {
            return (.breakbeat, swing.amount, breakSigns == 3 ? 0.8 : 0.5)
        }
        // Two-step: a kick on the one that skips beats 2 and 4, with kicks elsewhere.
        let skips = max(kick[4], kick[12]) < 0.5 * kick[0]
        let elsewhere = (0..<16).filter { !beats.contains($0) }.map { kick[$0] }.reduce(0, +)
        if kick[0] >= 0.5 * kickTop, skips, elsewhere >= 0.3 * kick[0], backbeat >= 0.4 * snareTop {
            let sure = 1 - max(kick[4], kick[12]) / max(kick[0], 1e-6)
            return (.twoStep, swing.amount, DeepMath.clamp(sure))
        }
        if kickOn >= 0.5, kickOff < 0.3 {
            return (.fourOnTheFloor, swing.amount, DeepMath.clamp((kickOn - kickOff) * 1.5))
        }
        return (.straight, swing.amount, 0.4)
    }

    /// How far the offbeats are pushed toward triplets, on the 8ths or the 16ths, whichever
    /// more: 0 straight, 1 a full triplet.
    static func swingOf(peaks: Peaks, from: Double, to: Double, grid: BeatGrid) -> (
        amount: Float, count: Int
    ) {
        var eighths: [Double] = []
        var sixteenths: [Double] = []
        for group in [peaks.mid, peaks.high] {
            for time in group.times where time >= from && time < to {
                var beat = ((time - grid.firstSeconds) / grid.beatSeconds)
                    .truncatingRemainder(dividingBy: 1)
                if beat < 0 { beat += 1 }
                if offbeat.contains(beat) { eighths.append(beat) }
                let half = (beat * 2).truncatingRemainder(dividingBy: 1)
                if offbeat.contains(half) { sixteenths.append(half) }
            }
        }
        func amount(_ phases: [Double]) -> Float {
            guard phases.count >= 8 else { return 0 }
            let sorted = phases.sorted()
            return DeepMath.clamp(Float((sorted[sorted.count / 2] - 0.5) / (2.0 / 3 - 0.5)))
        }
        return (max(amount(eighths), amount(sixteenths)), eighths.count + sixteenths.count)
    }
}
