import Analysis
import simd

/// Which earlier bar each bar of the song brings back, however long ago it was (plan entry 38 C, ADR
/// 0641). The loop reading looks 8 bars back at the most, so a riff that comes back after a break was
/// new to it. Here a bar is held against every one farther back by what the map keeps of it: each
/// drum's 16ths, and the bass's and the melody's notes. `LoopDraw` takes the link as far as the two
/// are alike and nothing nearer is. Worked out once, as the plan is laid. Values in, values out.
struct RiffReturns: Equatable {
    /// The bars alike are read over: those up to a bar or those from it, as the loops' are.
    static let window = DeepMap.Loops.window
    /// What two bars are short of being alike however much they agree, in hits and notes: a bar of a
    /// few kicks is like any other of a few kicks, and says little of a riff.
    static let unsure: Float = 3
    /// Two notes this near, in semitones, are one.
    static let sameNote: Float = 0.5
    /// How much more alike an earlier bar must be to be taken over a later one, or over one a whole
    /// number of phrases back: a riff comes back on its own first bar.
    static let laterGain = DeepMap.Loops.longerGain
    static let phrase = LoopCuts.phrase
    /// How much more alike than the bar a loop would repeat a returning one is, for it to be the one.
    static let gains: ClosedRange<Float> = 0.05...0.3

    /// The likenesses over which a bar comes to bring another back: a strong loop's bars are about 0.75
    /// alike here, where each hit the tracker missed counts.
    static let likenesses: ClosedRange<Float> = 0.5...0.75
    /// How much of the way from the song's usual likeness to whole that has to be, for it to be sure: any
    /// two bars of a steady beat are alike, and it isn't a riff that came back.
    static let surenesses: ClosedRange<Float> = 0.2...0.45

    /// The bar one brings back, how alike they are, and how sure it is that it does, 0 to 1 each.
    struct Link: Equatable {
        var bar: Int
        var alike: Float
        var sure: Float
    }

    /// What the map keeps of a bar: each drum's hits by their 16th, one between two shared out, and
    /// the notes, not a number where the tracker is unsure.
    private struct Bar: Equatable {
        var drums = [SIMD16<Float>](repeating: .zero, count: DeepMap.Hits.Drum.allCases.count)
        var bass = SIMD16<Float>(repeating: .nan)
        var melody = SIMD16<Float>(repeating: .nan)
        /// How much there is in it, in hits and notes.
        var size: Float = 0
    }

    private let bars: [Bar]
    /// Each bar's link, nil where none is alike at all.
    let links: [Link?]

    /// Those of `deep`; nil without its bars, or what they play.
    init?(_ deep: DeepMap?) {
        guard let deep, let loops = deep.loops, deep.hits != nil || deep.figures != nil else {
            return nil
        }
        bars = Self.bars(deep, loops)
        let count = bars.count
        let first = (DeepMap.Loops.lags.max() ?? 0) + 1
        // One bar against another is asked for by several windows.
        var own = [Float](repeating: 0, count: count * count)
        for bar in 0..<count {
            for earlier in 0..<max(bar - first + 1, 0) {
                own[bar * count + earlier] = Self.alike(bars[bar], bars[earlier])
            }
        }
        links = (0..<count).map { bar in
            var best: Link?
            var (bestScore, sum): (Float, Float) = (0, 0)
            for earlier in 0..<max(bar - first + 1, 0) {
                let alike = Self.windowed(bar, earlier, of: count) { own[$0 * count + $1] }
                sum += alike
                // The later of two as alike: its draws are the riff's last.
                let whole = (bar - earlier) % Self.phrase == 0
                let score =
                    alike + (whole ? Self.laterGain : 0)
                    + Self.laterGain * Float(earlier) / Float(count)
                if alike > 0, score > bestScore {
                    (best, bestScore) = (Link(bar: earlier, alike: alike, sure: 0), score)
                }
            }
            guard var best else { return nil }
            let usual = sum / Float(bar - first + 1)
            let over = (best.alike - usual) / max(1 - usual, 0.01)
            best.sure =
                TrackCharacter.smooth(best.alike, Self.likenesses)
                * TrackCharacter.smooth(over, Self.surenesses)
            return best
        }
    }

    private static func bars(_ deep: DeepMap, _ loops: DeepMap.Loops) -> [Bar] {
        let ends = loops.starts.dropFirst() + [loops.endSeconds]
        var bars = zip(loops.starts, ends).enumerated().map { index, span in
            var bar = Bar()
            let places = Double(LoopHit.places)
            let lead = LoopHit.placeLead / places * (span.1 - span.0)
            for hit in deep.hits?.from(span.0 - lead, to: span.1 - lead) ?? [] where hit.isHeard {
                let at = max((hit.seconds - span.0) / (span.1 - span.0) * places, 0)
                let place = min(Int(at), LoopHit.places - 1)
                let past = Float(min(at - Double(place), 1))
                let drum = Int(hit.drum.rawValue)
                bar.drums[drum][place] = max(bar.drums[drum][place], 1 - past)
                if place + 1 < LoopHit.places {
                    bar.drums[drum][place + 1] = max(bar.drums[drum][place + 1], past)
                }
            }
            if let figure = deep.figures?.bars[index] {
                for step in 0..<min(figure.bass.count, LoopHit.places) {
                    if let key = figure.bass[step] { bar.bass[step] = key }
                    if let key = figure.melody[step] { bar.melody[step] = key }
                }
            }
            return bar
        }
        for index in bars.indices {
            let bar = bars[index]
            bars[index].size =
                bar.drums.reduce(0) { $0 + ($1 * $1).sum() } + count(bar.bass .== bar.bass)
                + count(bar.melody .== bar.melody)
        }
        return bars
    }

    private static func count(_ mask: SIMDMask<SIMD16<Int32>>) -> Float {
        SIMD16<Float>.zero.replacing(with: 1, where: mask).sum()
    }

    /// How alike two bars are by themselves: twice what they share over what both hold.
    private static func alike(_ a: Bar, _ b: Bar) -> Float {
        var shared: Float = 0
        for drum in a.drums.indices { shared += (a.drums[drum] * b.drums[drum]).sum() }
        func same(_ a: SIMD16<Float>, _ b: SIMD16<Float>) -> Float {
            count((a - b) .<= sameNote .& (b - a) .<= sameNote)
        }
        shared += same(a.bass, b.bass) + same(a.melody, b.melody)
        return 2 * shared / (a.size + b.size + unsure)
    }

    /// How alike bar `bar` and an `earlier` one are with the bars around them, half by themselves:
    /// the mean of `own` over the window up to them or from them, the better.
    private static func windowed(
        _ bar: Int, _ earlier: Int, of count: Int, _ own: (Int, Int) -> Float
    ) -> Float {
        var (before, after): (Float, Float) = (0, 0)
        let here = own(bar, earlier)
        for step in 1..<window {
            if earlier >= step { before += own(bar - step, earlier - step) }
            if bar + step < count { after += own(bar + step, earlier + step) }
        }
        return (here + (here + max(before, after)) / Float(window)) / 2
    }

    /// How alike bar `bar` and an `earlier` one are.
    func alike(_ bar: Int, _ earlier: Int) -> Float {
        Self.windowed(bar, earlier, of: bars.count) { Self.alike(bars[$0], bars[$1]) }
    }

    /// The bar that `bar` brings back from `apart` bars back or more, and how likely it is to rather
    /// than repeat `near`, the bar the loop would; nil for none.
    func link(of bar: Int, near: Int?, apart: Int) -> (bar: Int, hold: Float)? {
        guard let link = links[bar], link.sure > 0, bar - link.bar >= apart else { return nil }
        let over =
            near.map { TrackCharacter.smooth(link.alike - alike(bar, $0), Self.gains) } ?? 1
        return over > 0 ? (link.bar, link.sure * over) : nil
    }
}
