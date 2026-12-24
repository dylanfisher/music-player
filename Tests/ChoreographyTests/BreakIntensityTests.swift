import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// Intense breaks answered as drops (ADR 0489): a dense stretch of snares, rolls and fills reads
/// as hard, with no map and no kick pattern, and takes the hard camera tier and the edge's hold;
/// a sparse beat and one fill alone don't, and Break Intensity 0 leaves the director as before.
@Suite(.largeStack) struct BreakIntensityTests {
    static let dt: Float = 1.0 / 60
    /// 120 BPM: a beat of 0.5 s, a sixteenth of 0.125 s.
    static let beat: Float = 0.5
    static let sixteenth = 0.125

    /// Where in a bar of 16 sixteenths each drum strikes.
    struct Bar {
        var kicks: Set<Int> = []
        var snares: Set<Int> = []
        var toms: Set<Int> = []
    }

    /// A break: kicks off the four, snares on two and four with ghost notes and a roll into
    /// each bar's end, a tom fill every second bar's last beat.
    static func dense(_ bar: Int) -> Bar {
        Bar(
            kicks: [0, 3, 8, 11], snares: [4, 6, 7, 10, 12, 13, 14, 15],
            toms: bar % 2 == 1 ? [12, 13, 14, 15] : [])
    }

    /// A plain beat: kicks on one and three, snares on two and four.
    static func sparse(_ bar: Int) -> Bar { Bar(kicks: [0, 8], snares: [4, 12]) }

    /// The plain beat with one bar's last beat a tom fill and a snare roll.
    static func oneFill(_ bar: Int) -> Bar {
        bar == 6
            ? Bar(kicks: [0, 8], snares: [4, 12, 13, 14, 15], toms: [12, 13, 14, 15])
            : sparse(bar)
    }

    /// What the drums tracker reports in the frame that ends at `seconds`, for the bars
    /// `bars` gives: each hit once, in the frame its sixteenth starts.
    static func drums(_ seconds: Double, _ bars: (Int) -> Bar) -> DrumReading {
        let now = Int((seconds / sixteenth).rounded(.down))
        let before = Int(((seconds - Double(dt)) / sixteenth).rounded(.down))
        guard now != before, seconds >= 0 else { return .none }
        let bar = bars(now / 16)
        let place = now % 16
        var reading = DrumReading.none
        if bar.kicks.contains(place) { (reading.kick, reading.kickConfidence) = (0.8, 0.4) }
        if bar.snares.contains(place) { (reading.snare, reading.snareConfidence) = (0.8, 0.5) }
        if bar.toms.contains(place) { reading.tom = 0.7 }
        return reading
    }

    /// Steps a reading over `seconds` of `bars` and returns it after each frame.
    static func run(
        _ bars: (Int) -> Bar, seconds: Double, seed: UInt32 = 7, lever: Float = 1
    ) -> [BreakIntensity] {
        var breaks = BreakIntensity()
        return (0..<Int(seconds * 60)).map { index in
            breaks.step(
                drums(Double(index) / 60, bars), seed: seed, lever: lever, beat: beat, dt: dt)
            return breaks
        }
    }

    /// The camera's tier on `run`'s hardness, from medium, through the tier's hysteresis, and
    /// how many times it changed.
    static func tiers(_ run: [BreakIntensity]) -> (last: CameraTier, changes: Int) {
        var tier = CameraTier.medium
        var changes = 0
        for breaks in run {
            let next = tier.next(hardness: breaks.hardness, calm: 0)
            if next != tier { changes += 1 }
            tier = next
        }
        return (tier, changes)
    }

    /// A dense break reads past the threshold within three bars and stays there, so the tier
    /// turns hard once; a plain beat stays far under it. Fails if the hits aren't counted
    /// against the tempo or the rolls and fills don't count.
    @Test func aDenseBreakReadsHardAndAPlainBeatDoesNot() {
        let dense = Self.run(Self.dense, seconds: 30)
        let threshold = dense.last!.threshold
        #expect(dense[Int(6 / Self.dt)...].allSatisfy { $0.density > threshold + 0.1 })
        #expect(Self.tiers(dense) == (.hard, 1))
        let sparse = Self.run(Self.sparse, seconds: 30)
        #expect(sparse.allSatisfy { $0.density < 0.1 }, "\(sparse.map(\.density).max()!)")
        #expect(Self.tiers(sparse) == (.medium, 0))
    }

    /// One fill in a plain beat lifts the reading for a bar and lets it down, never to the
    /// threshold's least.
    @Test func oneFillAloneDoesNotReadHard() {
        let run = Self.run(Self.oneFill, seconds: 30)
        let most = run.map(\.density).max()!
        #expect(most > 0.05 && most < BreakIntensity.thresholds.lowerBound, "\(most)")
        #expect(Self.tiers(run) == (.medium, 0))
    }

    /// The threshold comes from the track's seed, within the band: the same seed draws the
    /// same, others others.
    @Test func theThresholdIsTheTracksOwn() {
        let thresholds = (1...6).map { BreakIntensity.threshold(seed: $0) }
        #expect(thresholds.allSatisfy { BreakIntensity.thresholds.contains($0) })
        #expect(Set(thresholds).count == thresholds.count)
        #expect(
            Self.run(Self.sparse, seconds: 0.1, seed: 3).last!.threshold
                == BreakIntensity.threshold(seed: 3))
    }

    /// Breaks of every density from a plain beat to a dense one, snares at gaps of 0.55 to 1
    /// beat over a kick on each beat: the reading never moves more than its rise allows in a
    /// frame, and the tier changes at most once in each, so a break that sits at the threshold
    /// doesn't flap it. A change of track eases the threshold to the next track's.
    @Test func nothingJumpsAndTheTierDoesNotFlap() {
        let rise = 1 - exp(-Self.dt / (BreakDensity.riseBeats * Self.beat))
        for gap in stride(from: 0.55, through: 1.0, by: 0.01) {
            var breaks = BreakIntensity()
            var (tier, leaned) = (CameraTier.medium, CameraTier.medium)
            var (changes, last, lastHardness, steepest) = (0, Float(0), Float(0), Float(0))
            var leanedChanges = 0
            for index in 0..<Int(60 * 60) {
                let seconds = Double(index) / 60
                let beats = seconds / Double(Self.beat)
                let earlier = beats - Double(Self.dt / Self.beat)
                var drums = DrumReading.none
                if Int(beats.rounded(.down)) != Int(earlier.rounded(.down)) {
                    (drums.kick, drums.kickConfidence) = (0.8, 0.4)
                }
                if Int((beats / gap).rounded(.down)) != Int((earlier / gap).rounded(.down)) {
                    (drums.snare, drums.snareConfidence) = (0.8, 0.5)
                }
                // The track changes half way.
                breaks.step(
                    drums, seed: seconds < 30 ? 7 : 8, lever: 1, beat: Self.beat, dt: Self.dt)
                steepest = max(
                    steepest, abs(breaks.density - last), abs(breaks.hardness - lastHardness))
                (last, lastHardness) = (breaks.density, breaks.hardness)
                // After the reading's first two bars.
                guard seconds >= 4 else { continue }
                let next = tier.next(hardness: breaks.hardness, calm: 0)
                if next != tier { changes += 1 }
                tier = next
                // The hardness the director reads, leaned by the fill's slope (ADR 0501).
                let nextLeaned = leaned.next(hardness: breaks.leaning, calm: 0)
                if nextLeaned != leaned { leanedChanges += 1 }
                leaned = nextLeaned
            }
            #expect(steepest <= rise + 1e-4, "gap \(gap): \(steepest)")
            #expect(changes <= 1, "gap \(gap): the tier changed \(changes) times")
            #expect(leanedChanges <= 1, "gap \(gap): leaned, it changed \(leanedChanges) times")
        }
    }

    /// The fill's slope (ADR 0501) reads building while a plain beat turns into a dense break
    /// and falling away while the break thins back, near 0 once either holds, and moves no
    /// more than its ease allows a frame. Leaned by it, the hardness reaches the hard tier's
    /// point sooner on the way up and leaves it sooner on the way down.
    @Test func theFillSlopeReadsBuildingAndFallingAway() {
        // The change comes at bar 8, 16 s in.
        let building = Self.run({ $0 < 8 ? Self.sparse($0) : Self.dense($0) }, seconds: 40)
        let falling = Self.run({ $0 < 8 ? Self.dense($0) : Self.sparse($0) }, seconds: 40)
        let change = Int(16 / Self.dt)..<Int(24 / Self.dt)
        let settled = Int(36 / Self.dt)..<building.count
        let most = building[change].map(\.fillSlope).max()!
        let least = falling[change].map(\.fillSlope).min()!
        #expect(most > 0.4 && least < -0.4, "\(most) \(least)")
        #expect(building[settled].allSatisfy { abs($0.fillSlope) < 0.1 })
        #expect(falling[settled].allSatisfy { abs($0.fillSlope) < 0.1 })
        let ease = 2 * (1 - exp(-Self.dt / (BreakIntensity.slopeBeats * Self.beat)))
        for run in [building, falling] {
            let steepest = zip(run, run.dropFirst()).map { abs($1.fillSlope - $0.fillSlope) }.max()!
            #expect(steepest <= ease + 1e-5, "\(steepest)")
        }
        let hard = BreakIntensity.hardAt
        let up = (
            building.firstIndex { $0.leaning >= hard }!,
            building.firstIndex { $0.hardness >= hard }!
        )
        let down = (
            falling.lastIndex { $0.leaning >= hard }!, falling.lastIndex { $0.hardness >= hard }!
        )
        #expect(up.0 < up.1 && down.0 < down.1, "\(up) \(down)")
    }

    /// A break with no kick pattern, as the live analysis would give it: the level moderate, so
    /// the live part reads medium, the mids on each snare, hats on the eighths, kicks off the
    /// four.
    static func breakbeat(_ seconds: Double, _ bars: (Int) -> Bar) -> LiveFeatures {
        let place = Int((seconds / sixteenth).rounded(.down))
        let since = Float(seconds - Double(place) * sixteenth)
        let bar = bars(place / 16)
        let pulse = exp(-since / 0.1)
        let low: Float = bar.kicks.contains(place % 16) ? pulse : 0
        let mid: Float = bar.snares.union(bar.toms).contains(place % 16) ? pulse : 0
        let high: Float = place % 2 == 0 ? pulse : 0
        var bands = SIMD16<Float>(repeating: 0.4 + 0.2 * mid)
        for band in Orbs.lowBands { bands[band] = 0.4 + 0.3 * low }
        var features = LiveFeatures(
            bands: bands, level: 0.5 + 0.1 * max(low, mid), onsets: SIMD3(low, mid, high),
            isTapped: true)
        features.drums = drums(seconds, bars)
        return features
    }

    /// The director, with no map, over `seconds` of `bars` at Break Intensity `lever`: its
    /// camera tier after the tier's settling, and the largest edge hold.
    static func direct(_ bars: (Int) -> Bar, lever: Double, seconds: Double = 40) -> (
        tiers: Set<CameraTier>, edgeHold: Float, direction: [Direction]
    ) {
        var base = TuningValues()
        base[.breakIntensity] = lever
        var director = Director(seed: 5)
        var tiers: Set<CameraTier> = []
        var edgeHold: Float = 0
        var directions: [Direction] = []
        for index in 0..<Int(seconds * 60) {
            let time = Double(index) / 60
            let direction = director.step(
                features: breakbeat(time, bars), occupancy: nil, dt: dt, base: base)
            if time >= 20, let tier = director.cuts.tier { tiers.insert(tier) }
            edgeHold = max(edgeHold, direction.edgeHold)
            directions.append(direction)
        }
        return (tiers, edgeHold, directions)
    }

    /// Through the director: the dense break takes the hard tier and holds the edge; at Break
    /// Intensity 0 it doesn't, nor does a plain beat at 1. Fails if the director doesn't read
    /// the break into the part's hardness.
    @Test func theDirectorAnswersADenseBreakAsADrop() {
        let on = Self.direct(Self.dense, lever: 1)
        #expect(on.tiers == [.hard] && on.edgeHold > 0.9, "\(on.tiers) \(on.edgeHold)")
        #expect(on.direction.last!.breakIntensity > 0.9)
        let off = Self.direct(Self.dense, lever: 0)
        #expect(!off.tiers.contains(.hard) && off.edgeHold == 0, "\(off.tiers)")
        #expect(off.direction.allSatisfy { $0.breakIntensity == 0 })
        let sparse = Self.direct(Self.sparse, lever: 1)
        #expect(!sparse.tiers.contains(.hard) && sparse.edgeHold == 0, "\(sparse.tiers)")
    }

    /// At Break Intensity 0 the part's hardness over a dense break is the part's own, frame
    /// for frame, and the reading is 0, so the director is as before (its output is pinned by
    /// `PartTraitsTests.atPartShareZeroTheDirectorIsAsBefore`).
    @Test func atZeroThePartIsItsOwn() {
        var base = TuningValues()
        base[.breakIntensity] = 0
        var director = Director(seed: 5)
        for index in 0..<(20 * 60) {
            let direction = director.step(
                features: Self.breakbeat(Double(index) / 60, Self.dense), occupancy: nil,
                dt: Self.dt, base: base)
            let own = PartReading(plan: nil, position: nil, live: director.intensity.value)
                .hardness(of: director.shown.hardness)
            #expect(director.partHardness(at: nil) == own && direction.breakIntensity == 0)
            if director.partHardness(at: nil) != own { return }
        }
    }

    /// A drum solo the tracker hears little of (Hardcore Raver 2:56) reads as a break from the
    /// map: the bass gone, the drums strong and the hats busy. With the bass in, a steady kick, or
    /// no usual bass, the drums alone say nothing.
    @Test func aDrumSoloIsABreak() {
        func solo(bass: Float = 0, kicks: Int = 1, usual: Float = 0.6) -> Float {
            let bar = ComebackTests.bar
            var map = ComebackTests.map()
            let within: (Int) -> Bool = {
                (32 * bar..<ComebackTests.at).contains(Double($0) + 0.5)
            }
            map.layers = SoundLayers(
                drums: LayerReturnTests.layer(duration: 56 * bar) { _ in 0.75 },
                bass: LayerReturnTests.layer(duration: 56 * bar) { within($0) ? bass : usual })
            var deep = DirectorPhraseTests.deep(
                grid: map.beats!, phraseFirstBar: 0, downbeat: 0.9, sections: map.sections)
            deep.kick = KickPatternTests.kick(bars: 56) { _ in kicks }
            deep.hats = KickPatternTests.kick(bars: 56) { _ in 10 }
            map.deep = deep
            return BreakIntensity.solo(
                SongPlan(map: map, families: [], phraseBeats: 16), at: 38 * bar)
        }
        #expect(solo() > 0.95)
        #expect(solo(bass: 0.5) == 0)
        #expect(solo(kicks: 4) < 0.05)
        #expect(solo(usual: 0.1) == 0)
        var breaks = BreakIntensity()
        for _ in 0..<600 { breaks.step(.none, seed: 7, solo: 1, lever: 1, beat: 0.4, dt: Self.dt) }
        #expect(breaks.reading > BreakIntensity.thresholds.upperBound)
    }
}
