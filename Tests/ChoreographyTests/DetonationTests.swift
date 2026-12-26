import Testing

@testable import Analysis
@testable import Choreography

/// When the director sets off a chain of detonations (ADR 0540) and what the music gives it: by
/// chance on drums as thick and loud as a fill's; never on a plain beat, over or soon after a burst
/// or a comet, before the last chain has settled, or at the lever's 0. How it goes on is the
/// flock's, on the GPU (`DetonationWiringTests`).
@Suite(.largeStack) struct DetonationTests {
    static let fps = 60.0
    static let beat = 60.0 / 138

    /// Hard music whose drums are four on the floor under claps, and from each of `runs` a bar of
    /// snares on the sixteenths.
    static func music(_ seconds: Double, runs: [Double]) -> LiveFeatures {
        func struck(every period: Double, offset: Double = 0) -> Bool {
            let now = ((seconds - offset) / period).rounded(.down)
            return now != ((seconds - offset - 1 / fps) / period).rounded(.down)
        }
        var features = DirectorTests.hard(seconds)
        var drums = DrumReading.none
        if struck(every: beat) { (drums.kick, drums.kickConfidence) = (0.9, 0.9) }
        if struck(every: 2 * beat, offset: beat) {
            (drums.snare, drums.snareConfidence) = (0.8, 0.5)
        }
        let runs = runs.contains { seconds >= $0 && seconds < $0 + 4 * beat }
        if runs, struck(every: beat / 4) { (drums.snare, drums.snareConfidence) = (0.9, 0.5) }
        features.drums = drums
        return features
    }

    struct Seen {
        var starts: [Double] = []
        /// How long each lasted.
        var lengths: [Double] = []
        var events: [Double] = []
    }

    static func seen(
        runs: [Double], lever: Double = 1, seconds: Double = 60, seed: UInt32 = 5
    ) -> Seen {
        var director = Director(seed: seed)
        var base = TuningValues()
        base[.chainDetonation] = lever
        var seen = Seen()
        var wasRunning = false
        for frame in 0..<Int(seconds * fps) {
            let now = Double(frame) / fps
            let direction = director.step(
                features: music(now, runs: runs), occupancy: 0.3, dt: Float(1 / fps), base: base)
            if director.detonation.isRunning, !wasRunning { seen.starts.append(now) }
            if wasRunning, !director.detonation.isRunning, let start = seen.starts.last {
                seen.lengths.append(now - start)
            }
            wasRunning = director.detonation.isRunning
            if direction.burst > 0 || direction.comet > 0 { seen.events.append(now) }
            if lever == 0 { #expect(direction.detonation == .init()) }
        }
        return seen
    }

    @Test func thickDrumsMaySetOffAChain() {
        let runs = [30.0, 50]
        var (starts, lengths) = (0, Set<Double>())
        for seed in UInt32(5)...8 {
            let seen = Self.seen(runs: runs, seed: seed)
            starts += seen.starts.count
            for start in seen.starts {
                #expect(runs.contains { start >= $0 && start < $0 + 4.1 * Self.beat })
                #expect(seen.events.allSatisfy { start - $0 > 8 * Self.beat || $0 > start })
            }
            lengths.formUnion(seen.lengths)
        }
        print("detonations: \(starts) of 8 runs, seconds \(lengths)")
        #expect((3...8).contains(starts) && lengths.count > 1)
        #expect(Self.seen(runs: []).starts.isEmpty)
        #expect(Self.seen(runs: runs, lever: 0).starts.isEmpty)
    }

    /// A quiet run in a build on a soft track, as Love Alive's at 1:23 against its loudest, sets
    /// nothing off, where the same drums loud in a hard track's main part mostly do.
    @Test func quietDrumsInABuildSetNothingOff() {
        func started(level: Float, fits: Float) -> Int {
            (UInt32(1)...20).filter { seed in
                var cue = DetonationCue()
                return (0..<240).contains { frame in
                    var drums = DrumReading.none
                    if frame % 8 == 0 { (drums.snare, drums.snareConfidence) = (0.9, 0.5) }
                    return cue.step(
                        DetonationCue.Moment(
                            drums: drums, level: level, loudest: 0.8, fits: fits, free: true,
                            beat: 0.5, seed: seed, lever: 1), isRunning: false, dt: 1 / 60
                    ).starts
                }
            }.count
        }
        #expect(started(level: 0.64, fits: DetonationCue.fits(.build, hardness: 0.17)) == 0)
        #expect(started(level: 0.8, fits: DetonationCue.fits(.main, hardness: 0.8)) >= 15)
    }

    /// The seconds a chain by hand runs, with a drum of `size` on each of `drums`, and the hit and
    /// the seed it starts with.
    static func byHand(_ chain: inout Detonation, drums: [Double] = [], size: Float = 0.9)
        -> (seconds: Double, hit: Float, seed: Float)
    {
        // The drums were there already as it was fired.
        if !drums.isEmpty { chain.step(hit: size, seed: 3, beat: 0.5, lever: 1, dt: 1 / 60) }
        chain.fire()
        var one = (seconds: 0.0, hit: Float(0), seed: Float(0))
        for frame in 0..<(14 * 60) {
            let now = Double(frame) / 60
            let hit = drums.contains { $0 > now - 1 / 60.0 && $0 <= now }
            chain.step(hit: hit ? size : 0, seed: 3, beat: 0.5, lever: 1, dt: 1 / 60)
            if chain.frame.starts { (one.hit, one.seed) = (chain.frame.hit, chain.frame.seed) }
            if chain.isRunning { one.seconds = now }
        }
        return one
    }

    /// Each chain by hand starts at once with a draw of its own, on the loudest drum of the last beat
    /// or so and not a softer one since, and runs on while loud drums go on, though not for good,
    /// and longer than on soft ones.
    @Test func aChainFollowsTheDrums() {
        var chain = Detonation()
        #expect(Set((0..<20).map { _ in Self.byHand(&chain).seed }).count >= 19)
        let all = (0..<56).map { 0.25 * Double($0) }
        let steady = Self.byHand(&chain, drums: all)
        var quiet = Detonation()
        let soft = Self.byHand(&quiet, drums: all, size: 0.2)
        let stopped = Self.byHand(&chain, drums: [0.1])
        #expect(steady.seconds < 10 && steady.seconds > soft.seconds + 1)
        #expect(soft.seconds > stopped.seconds && stopped.seconds > 0.4)
        #expect(soft.hit > 0 && soft.hit < 0.6 * stopped.hit)
        chain.step(hit: 0.9, seed: 3, beat: 0.5, lever: 1, dt: 1 / 60)
        chain.step(hit: 0.3, seed: 3, beat: 0.5, lever: 1, dt: 1 / 60)
        chain.fire()
        chain.step(hit: 0, seed: 3, beat: 0.5, lever: 1, dt: 1 / 60)
        #expect(chain.frame.starts && chain.frame.hit == stopped.hit)
    }

    /// A quiet drum blows softer than a loud one the tracker is as sure of, and the chains of a
    /// set grow harder until a burst.
    @Test func quietDrumsAndASetsFirstChainAreSofter() {
        var cue = DetonationCue()
        var drums = DrumReading.none
        (drums.snare, drums.snareConfidence) = (1, 0.5)
        let hits = [Float(0.8), 0.7, 0.6].map { level in
            cue.step(
                DetonationCue.Moment(
                    drums: drums, level: level, free: false, beat: 0.5, seed: 1, lever: 1),
                isRunning: false, dt: 0.2
            ).hit
        }
        #expect(hits[0] == 1 && hits[1] < 0.8 && hits[2] < 0.4, "\(hits)")
        var chain = Detonation()
        var forces: [Float] = []
        for _ in 0..<8 {
            _ = Self.byHand(&chain)
            forces.append(chain.force)
        }
        #expect(zip(forces, forces.dropFirst()).allSatisfy { $0 < $1 || $1 == 1 }, "\(forces)")
        chain.giveWay()
        #expect(chain.force == 0)
    }

    /// A mapped fill's chain that keeps its end stays hot until the beat after it, whose drum is its
    /// last and lights nothing more, as large as that drum is.
    @Test func aFillsLastDrumEndsItsChain() {
        let fill = DeepMap.Moment(kind: .fill, seconds: 10, endSeconds: 12, confidence: 1)
        var chains = 0
        for seed in UInt32(1)...12 {
            var (cue, chain) = (DetonationCue(), Detonation())
            var last: (seconds: Double, spreads: Bool)?
            for frame in 0..<(20 * 60) {
                let now = Double(frame) / 60
                var drums = DrumReading.none
                if now < 12.2, frame % 8 == 0 { (drums.snare, drums.snareConfidence) = (1, 0.5) }
                let call = cue.step(
                    DetonationCue.Moment(
                        drums: drums, moments: [fill], position: now, free: now >= 9.9, beat: 0.5,
                        seed: seed, lever: 1), isRunning: chain.isRunning, dt: 1 / 60)
                chain.step(
                    starts: call.starts && call.hasEnd, hasEnd: call.hasEnd, hit: call.hit,
                    ends: call.ends, spread: call.spread, seed: seed, beat: 0.5, lever: 1,
                    dt: 1 / 60)
                if chain.frame.runs, chain.frame.hit > 0 { last = (now, chain.frame.spreads) }
            }
            if let last {
                chains += 1
                #expect(abs(last.seconds - 12) < 0.15, "seed \(seed) at \(last)")
                #expect(!last.spreads)
            }
        }
        #expect((3...11).contains(chains), "\(chains) of 12 fills")
    }
}
