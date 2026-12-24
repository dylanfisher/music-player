import Testing

@testable import Analysis
@testable import Choreography

/// When the director sets off a chain of detonations (ADR 0540): by chance on drums as thick and
/// loud as a fill's, a pocket a hit, each chain its own course; never on a plain beat, over
/// or soon after a burst or a comet, before the last chain has settled, or at the lever's 0.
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
        /// Each blast's second and radius.
        var blasts: [(seconds: Double, radius: Float, isLast: Bool)] = []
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
            wasRunning = director.detonation.isRunning
            for pocket in direction.detonation.pockets where pocket.since == 0 {
                seen.blasts.append((now, pocket.radius, pocket.isLast))
            }
            if direction.burst > 0 || direction.comet > 0 { seen.events.append(now) }
            if lever == 0 { #expect(direction.detonation == .init()) }
        }
        return seen
    }

    @Test func thickDrumsMaySetOffAChain() {
        let runs = [30.0, 50]
        var (starts, counts) = (0, Set<Int>())
        for seed in UInt32(5)...8 {
            let seen = Self.seen(runs: runs, seed: seed)
            starts += seen.starts.count
            for start in seen.starts {
                #expect(runs.contains { start >= $0 && start < $0 + 4.1 * Self.beat })
                #expect(seen.events.allSatisfy { start - $0 > 8 * Self.beat || $0 > start })
                counts.insert(
                    seen.blasts.filter { $0.seconds > start && $0.seconds < start + 9 }.count)
            }
        }
        print("detonations: \(starts) of 8 runs, blasts \(counts)")
        #expect((3...8).contains(starts) && counts.count > 1)
        #expect(Self.seen(runs: []).blasts.isEmpty)
        #expect(Self.seen(runs: runs, lever: 0).blasts.isEmpty)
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

    /// The seconds after its start and the radius of each blast of a chain by hand, with a drum
    /// on each of `drums`.
    static func byHand(_ chain: inout Detonation, drums: [Double] = []) -> [(Double, Float)] {
        var blasts: [(Double, Float)] = []
        // The drums were there already as it was fired.
        if !drums.isEmpty { chain.step(hit: 0.9, seed: 3, beat: 0.5, lever: 1, dt: 1 / 60) }
        chain.fire()
        for frame in 0..<(14 * 60) {
            let now = Double(frame) / 60
            let hit = drums.contains { $0 > now - 1 / 60.0 && $0 <= now }
            chain.step(hit: hit ? 0.9 : 0, seed: 3, beat: 0.5, lever: 1, dt: 1 / 60)
            blasts += chain.frame.pockets.filter { $0.since == 0 }.map { (now, $0.radius) }
        }
        return blasts
    }

    /// One chain after another differs in how many blasts it has, when they come and which is
    /// the largest; and where drums are heard, each blast by hand is a drum's.
    @Test func noTwoChainsRunTheSame() {
        var chain = Detonation()
        let chains = (0..<30).map { _ in Self.byHand(&chain) }
        #expect(Set(chains.map(\.count)).count >= 5, "\(chains.map(\.count))")
        let lastIsLargest = chains.filter { one in one.allSatisfy { $0.1 <= one.last!.1 } }
        #expect((6...22).contains(lastIsLargest.count), "\(lastIsLargest.count) of 30")
        #expect(Set(chains.map { $0.map { Int($0.0 * 60) } }).count >= 28)
        let drums = [0.2, 0.45, 1.0, 1.25, 1.4, 1.9, 2.2, 2.7, 3.0, 3.3]
        for _ in 0..<10 {
            let blasts = Self.byHand(&chain, drums: drums).filter { $0.0 < 3.3 }
            #expect(!blasts.isEmpty)
            #expect(blasts.allSatisfy { blast in drums.contains { abs($0 - blast.0) < 0.02 } })
        }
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

    /// A mapped fill's chain that keeps its end ends on the beat after it, however many hits it has.
    @Test func aFillsLastBlastIsItsEnd() {
        let fill = DeepMap.Moment(kind: .fill, seconds: 10, endSeconds: 12, confidence: 1)
        var chains = 0
        for seed in UInt32(1)...12 {
            var (cue, chain) = (DetonationCue(), Detonation())
            var last: Double?
            var (finds, pockets) = (0, Set<Int>())
            for frame in 0..<(20 * 60) {
                let now = Double(frame) / 60
                var drums = DrumReading.none
                if now < 12.2, frame % 8 == 0 { (drums.snare, drums.snareConfidence) = (1, 0.5) }
                let call = cue.step(
                    DetonationCue.Moment(
                        drums: drums, moments: [fill], position: now, free: now >= 9.9, beat: 0.5,
                        seed: seed, lever: 1), isRunning: chain.isRunning, dt: 1 / 60)
                chain.step(
                    starts: call.starts && call.hasEnd, hasEnd: true, hit: call.hit,
                    ends: call.ends, left: call.left, seed: seed, beat: 0.5, lever: 1, dt: 1 / 60)
                finds += chain.frame.find == nil ? 0 : 1
                pockets.formUnion(chain.frame.pockets.map(\.place))
                if chain.frame.pockets.contains(where: { $0.isLast && $0.since == 0 }) {
                    last = now
                }
            }
            // Each pocket is looked for once, the first with the others.
            #expect(finds == pockets.count)
            if let last {
                chains += 1
                #expect(abs(last - 12) < 0.02, "seed \(seed) at \(last)")
            }
        }
        #expect((3...11).contains(chains), "\(chains) of 12 fills")
    }
}
