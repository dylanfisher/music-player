import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// A hit's edge push in patches (ADR 0491): the share of the edge a hit pushes is a third on
/// most music and eases to the whole outline only in short bursts on hard, fast music; the
/// patches' seed is new on each kick; Edge Patches 0 leaves the director as it was.
@Suite(.largeStack) struct EdgePatchesTests {
    static let dt: Float = 1.0 / 60

    /// Steps `patches` for `seconds` at a beat `beat` long, a kick on every beat, on music of
    /// `hardness`, and returns each frame's share and seed.
    static func run(
        _ patches: inout EdgePatches, seconds: Float, beat: Float, hardness: Float
    ) -> [(share: Float, seed: UInt32)] {
        (0..<Int(seconds / dt)).map { index in
            let time = Float(index) * dt
            let beats = Int(time / beat)
            let kick = time - Float(beats) * beat < dt
            patches.step(
                kick: kick, beats: beats, hardness: hardness, calm: 0, seed: 7, beat: beat,
                dt: dt)
            return (patches.share, patches.seed)
        }
    }

    /// Medium music, and hard music at a slow beat, keep a third of the edge throughout.
    /// Hard music at 133 BPM takes the whole outline for a bar now and then, a short share of
    /// the time, eased: never more than the rise's step a frame, never two bars on end.
    @Test func aThirdOnMostMusicTheWholeOutlineInShortBurstsOnFastHardMusic() {
        for (beat, hardness) in [(Float(0.45), Float(0.3)), (0.6, 1)] {
            var patches = EdgePatches()
            let frames = Self.run(&patches, seconds: 60, beat: beat, hardness: hardness)
            #expect(frames.allSatisfy { $0.share == EdgePatches.share }, "\(beat) \(hardness)")
        }
        var patches = EdgePatches()
        let frames = Self.run(&patches, seconds: 120, beat: 0.45, hardness: 1)
        let whole = frames.filter { $0.share > 0.99 }.count
        #expect(whole > 0)
        #expect(Float(whole) < 0.35 * Float(frames.count), "\(whole) of \(frames.count)")
        let bar = Int(4 * 0.45 / Self.dt)
        var run = 0
        var longest = 0
        for frame in frames {
            run = frame.share > 0.99 ? run + 1 : 0
            longest = max(longest, run)
        }
        #expect(longest <= bar, "\(longest) frames whole")
        let steps = zip(frames, frames.dropFirst()).map { abs($1.share - $0.share) }
        let rise = Self.dt * (1 - EdgePatches.share) / EdgePatches.riseSeconds
        #expect(steps.max()! <= rise + 1e-6)
    }

    /// An acid line's filter opening over 8 s and closing over 8 s, a kick on every beat:
    /// the share climbs with it and comes back to a third, a step no longer than the ease's,
    /// and a hard bar's whole outline still leads.
    @Test func anAcidLineRoughensTheEdgeAsItOpens() {
        func run(_ patches: inout EdgePatches, hardness: Float, _ acid: (Float) -> Float)
            -> [Float]
        {
            (0..<(20 * 60)).map { index in
                let time = Float(index) * Self.dt
                patches.step(
                    kick: index % 27 == 0, beats: index / 27, hardness: hardness, calm: 0,
                    acid: acid(time), seed: 7, beat: 0.45, dt: Self.dt)
                return patches.share
            }
        }
        var patches = EdgePatches()
        let shares = run(&patches, hardness: 0.3) { max(1 - abs($0 - 8) / 8, 0) }
        #expect(shares[4 * 60] > EdgePatches.share + 0.1 && shares[8 * 60] > shares[4 * 60])
        #expect(shares.max()! <= EdgePatches.roughShare)
        #expect(abs(shares.last! - EdgePatches.share) < 1e-6)
        let rise = Self.dt * (1 - EdgePatches.share) / EdgePatches.riseSeconds
        #expect(zip(shares, shares.dropFirst()).allSatisfy { abs($1 - $0) <= rise + 1e-6 })
        var hard = EdgePatches()
        #expect(run(&hard, hardness: 1) { _ in 1 }.max()! > 0.99)
    }

    /// Through the director, a resonant line held open widens the patches at Acid Rise 1; at 0
    /// they are those of music with no line.
    @Test func theDirectorWidensThePatchesUnderAnAcidLine() {
        func run(_ lever: Double, line: Bool) -> [Float] {
            var base = TuningValues()
            base[.acidRise] = lever
            return DirectorTests.run(
                seconds: 8, base: base, director: Director(seed: 5),
                source: { seconds in
                    var features = DirectorTests.hard(seconds)
                    if line {
                        features.synth.acidResonance = 0.6
                        features.synth.acidTravel = 1
                        features.synth.acidFrequency = 0.9
                    }
                    return features
                }
            ).map(\.direction.edgePatches)
        }
        let (open, off) = (run(1, line: true), run(0, line: true))
        // 4 s is longer than a whole bar's outline and its fall.
        #expect(open.suffix(4 * 60).min()! > EdgePatches.share + 0.1)
        #expect(off == run(0, line: false))
    }

    /// Each kick draws new patches: the seed changes on every beat's kick and holds between.
    @Test func eachKickDrawsNewPatches() {
        var patches = EdgePatches()
        let frames = Self.run(&patches, seconds: 10, beat: 0.5, hardness: 0.3)
        let seeds = stride(from: 15, to: frames.count, by: 30).map { frames[$0].seed }
        #expect(Set(seeds).count == seeds.count)
        #expect(frames[31].seed == frames[59].seed)
    }

    /// Through the director: at Edge Patches 0 its values are 0 and the share never moves;
    /// at 1 the share is a third or more and the seed changes over the run.
    @Test func theDirectorGivesTheShareAndTheSeed() {
        func run(_ lever: Double) -> [DirectorTests.Frame] {
            var base = TuningValues()
            base[.edgePatches] = lever
            return DirectorTests.run(
                seconds: 20, base: base, director: Director(seed: 5),
                map: PartTraitsTests.hard.map, source: DirectorTests.hard)
        }
        let off = run(0)
        #expect(off.allSatisfy { $0.direction.edgePatches == 0 && $0.direction.edgePatchSeed == 0 })
        let on = run(1)
        #expect(on.allSatisfy { $0.direction.edgePatches >= EdgePatches.share - 1e-6 })
        #expect(Set(on.map(\.direction.edgePatchSeed)).count > 10)
    }
}
