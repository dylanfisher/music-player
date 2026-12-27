import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The music coming back after a breakdown, answered as a small drop (`Score.comebacks(of:)`,
/// ADR 0527), on a generated track at 138 BPM: a drop at bar 16, a breakdown at 32 and its
/// return at 44, an arrival or a drop.
@Suite(.largeStack) struct ComebackTests {
    typealias Part = SongPlanTests.Part

    static let bar = 4 * SongPlanTests.beat
    static let at = 44 * bar
    static let fps = 60.0

    static func map(
        returnsTo intensity: Float = 0.85, rank: Int? = 1, drop: Int? = nil, breakdown: Int = 12,
        calm: Float = 0.1
    ) -> SongMap {
        SongPlanTests.map(
            duration: 56 * bar,
            [
                Part(start: 0, kind: .main, intensity: 0.5),
                Part(start: 16 * bar, kind: .drop, intensity: 0.95, dropRank: 1),
                Part(start: Double(44 - breakdown) * bar, kind: .breakdown, intensity: 0.2),
                Part(
                    start: at, kind: drop == nil ? .main : .drop, intensity: intensity,
                    dropRank: drop, arrivalRank: drop == nil ? rank : nil),
            ], calm: calm)
    }

    /// Hard music, thin and quiet with no kick in the breakdown.
    static func music(_ seconds: Double) -> LiveFeatures {
        let full = DirectorTests.hard(seconds)
        guard seconds >= 32 * bar, seconds < at - 1e-6 else { return full }
        return LiveFeatures(
            bands: SIMD16(repeating: 0.4), level: 0.6, onsets: SIMD3(0, 0, full.onsets[2]),
            isTapped: true)
    }

    struct Frame {
        /// Beats from the return.
        var beats: Double
        var direction: Direction
        var changes: Int
        var build: Float
        var answersReturn: Bool
    }

    /// The director from 24 beats before the return to 16 after, playing from the drop.
    static func direct(_ map: SongMap, lever: Double) -> [Frame] {
        var base = TuningValues()
        base[.entranceAnswer] = lever
        // Compositions, drawn a look, would come and go over it (ADR 0523).
        base[.ikebana] = 0
        // A drop that acts on the look lets the body out another way (ADR 0543).
        base[.dropActs] = 0
        // The bass's notes are no part of a return (ADR 0542).
        base[.bassNotes] = 0
        // And the spin the flock keeps, and what a drop does to it (ADR 0546).
        (base[.momentum], base[.dropVerbs]) = (0, 0)
        // Nor are the flock's own time and its rest (ADR 0547, 0548).
        (base[.catchRelease], base[.quietRest]) = (0, 0)
        // Nor is how loud a part is against its intensity (ADR 0555).
        base[.fierceParts] = 0
        // And what a swell sounds like (ADR 0550).
        (base[.swellStir], base[.wobbleRock]) = (0, 0)
        // And what hits leave in the shape (ADR 0551).
        base[.shapeMemory] = 0
        // Nor strands that follow a line and looks that assemble (ADR 0553, 0554); the
        // hash is with Long Blend at 0 and with a section's turn answered (ADR 0553).
        (base[.lineStrands], base[.lookBlend]) = (0, 0)
        // Nor what it does with the picture, nor the run-up to a drop (ADR 0556).
        (base[.loudLead], base[.dropRunUp]) = (0, 0)
        // Nor the track's own colors (ADR 0567).
        base[.colorSchemes] = 0
        // Nor where the camera looks and goes (ADR 0561).
        base[.cameraExplore] = 0
        // Nor what may live past the old edge (ADR 0573).
        base[.largerWorld] = 0
        // Nor values that drift together (ADR 0585).
        base[.sharedDrift] = 0
        // Nor what the readings move drawn per track (ADR 0587).
        base[.drawnWiring] = 0
        // Nor colors the particles hand on (ADR 0588).
        base[.inheritedColor] = 0
        base[.manyFlocks] = 0
        // Nor parts of the body that hear parts of the music (ADR 0640).
        base[.listeningAreas] = 0
        // Nor sections that keep the form (ADR 0645).
        base[.scenePressures] = 0
        // Nor mingles the music leads (ADR 0639).
        base[.formSpread] = 0
        // Nor a mass that passes by (ADR 0577).
        base[.flyby] = 0
        var director = Director()
        director.startTrack(nil, seed: 3)
        director.useMap(map)
        return (Int(12 * bar * fps)..<Int((at + 4 * bar) * fps)).compactMap { index in
            let seconds = Double(index) / fps
            let direction = director.step(
                features: music(seconds), occupancy: nil, dt: Float(1 / fps), base: base,
                position: seconds)
            let beats = (seconds - at) / SongPlanTests.beat
            guard beats >= -24 else { return nil }
            return Frame(
                beats: beats, direction: direction, changes: director.looks.changes,
                build: director.build.value,
                answersReturn: direction.bassReturn > 0)
        }
    }

    /// At Entrance Answer 0 the director over a comeback is as it was before it had an answer,
    /// value for value: FNV-1a over every tenth frame's direction as text.
    @Test func atZeroTheDirectorIsAsBefore() {
        var print: UInt64 = 0xcbf2_9ce4_8422_2325
        for rank in [1, 2] {
            let frames = Self.direct(Self.map(rank: rank), lever: 0)
            for frame in frames.enumerated().filter({ $0.offset % 10 == 0 }) {
                // A free body's growth, which Bound Outline scales, came after (ADR 0614).
                var direction = frame.element.direction
                direction.body.free = FreeGrowth.Frame()
                for byte in PartTraitsTests.text(of: direction).utf8 {
                    print = (print ^ UInt64(byte)) &* 0x100_0000_01b3
                }
            }
        }
        // The hash is with the budget's higher floors and hits that stand out (ADR 0592).
        #expect(String(print, radix: 16) == "24ed3a80f56581af")
    }

    /// The most of `value` from the return to `beats` after it.
    static func most(
        _ frames: [Frame], beats: Double = 4, _ value: (Direction) -> Float
    ) -> Float {
        frames.filter { $0.beats >= -0.01 && $0.beats <= beats }.map { value($0.direction) }.max()!
    }

    /// Whether the look changes once near the return, on its beat.
    static func changesOnTheBeat(_ frames: [Frame]) -> Bool {
        let changes = zip(frames, frames.dropFirst()).filter { $0.changes != $1.changes }
            .map(\.1.beats).filter { $0 > -9 && $0 < 8 }
        return changes.count == 1 && abs(changes[0]) < 0.1
    }

    /// On a track with a drop, the return is built up to, let out, lit, sped up and given a new
    /// look on its beat, more than with no answer; a lesser drop there is built up to further,
    /// let out more and bursts harder; a second-ranked return gets less than the first.
    @Test func aComebackIsASmallerDrop() {
        let none = Self.direct(Self.map(), lever: 0)
        let first = Self.direct(Self.map(), lever: 1)
        let second = Self.direct(Self.map(rank: 2), lever: 1)
        let drop = Self.direct(Self.map(drop: 2), lever: 1)
        let release = [none, second, first, drop].map { Self.most($0) { $0.release } }
        #expect(zip(release, release.dropFirst()).allSatisfy { $0 + 0.02 < $1 }, "\(release)")
        let bursts = [none, second, first, drop].map { Self.most($0) { $0.burst } }
        #expect(zip(bursts, bursts.dropFirst()).allSatisfy { $0 < $1 }, "\(bursts)")
        #expect(bursts[2] < 0.7 * bursts[3], "\(bursts)")
        #expect(Self.most(first, beats: 8) { $0.light } > Self.most(none, beats: 8) { $0.light })
        #expect(
            Self.most(first, beats: 8) { $0.topSpeed } > Self.most(none, beats: 8) { $0.topSpeed })
        let built = [second, drop].map { $0.last { $0.beats < -0.5 }!.build }
        #expect(built[0] > 0.3 && built[0] < built[1], "\(built)")
        #expect([first, second].allSatisfy { Self.changesOnTheBeat($0) })
    }

    /// The size grows with the rise, the rank and the breakdown's length; a part that a drop
    /// opens, one no more intense than the breakdown, or one after a main part is none.
    @Test func aComebackIsSizedByTheMusic() {
        func size(_ map: SongMap) -> Float? {
            SongPlan(map: map, families: [], phraseBeats: 16).entering.first {
                abs($0.seconds - Self.at) < 0.01
            }?.comeback?.size
        }
        let whole = size(Self.map(breakdown: 14))!
        #expect(whole > 0.8 && whole <= Comeback.sizes.upperBound)
        #expect(size(Self.map(returnsTo: 0.6, breakdown: 14))! < whole)
        #expect(size(Self.map(rank: 3, breakdown: 14))! < whole)
        #expect(size(Self.map(breakdown: 5))! < whole)
        #expect(size(Self.map(drop: 2)) == nil)
        #expect(size(Self.map(returnsTo: 0.3, rank: nil)) == nil)
    }

    /// The drums, their layer and the bass come back on the return's beat too: one entrance is
    /// planned there, one burst fires and the look changes once, and no return is answered
    /// beside it.
    @Test func aSharedBeatHasOneAnswer() throws {
        var map = Self.map(rank: 2)
        let plays: (Int) -> Bool = { !(32..<44).contains($0) }
        var deep = DirectorPhraseTests.deep(
            grid: map.beats!, phraseFirstBar: 0, downbeat: 0.9,
            moments: [
                DeepMap.Moment(
                    kind: .bassReturn, seconds: Self.at, endSeconds: nil, confidence: 0.9)
            ], sections: map.sections)
        deep.kick = KickPatternTests.kick(bars: 56) { plays($0) ? 4 : 0 }
        deep.hats = KickPatternTests.kick(bars: 56) { plays($0) ? 8 : 0 }
        map.deep = deep
        let drums = LayerReturnTests.layer(duration: 56 * Self.bar) {
            Double($0) >= 32 * Self.bar && Double($0) < Self.at - 0.5 ? 0.1 : 0.8
        }
        map.layers = SoundLayers(drums: drums)
        let plan = SongPlan(map: map, families: [], phraseBeats: 16)
        let near = plan.entering.filter { abs($0.seconds - Self.at) <= Self.bar }
        #expect(near.count == 1 && near[0].comeback != nil && near[0].away > 0, "\(near)")
        try #require(plan.score.bassReturns.contains { abs($0.seconds - Self.at) <= Self.bar })
        let frames = Self.direct(map, lever: 1)
        #expect(frames.filter { $0.direction.burst > 0 }.count == 1)
        #expect(!frames.contains { $0.answersReturn })
        #expect(Self.changesOnTheBeat(frames))
    }

    /// Drums that step up into a strong arrival with no breakdown before it (Glob 4:54) are
    /// answered on its beat, on the look that is there, whose section's own change waits; with
    /// drums as strong before it, or at Entrance Answer 0, nothing is.
    @Test func drumsSteppingUpPlayOnTheLookOnScreen() {
        func map(before: Float) -> SongMap {
            let parts = [
                Part(start: 0, kind: .main, intensity: 0.5),
                Part(start: 16 * Self.bar, kind: .drop, intensity: 0.95, dropRank: 1),
                Part(start: Self.at, kind: .main, intensity: 0.95, arrivalRank: 1),
            ]
            var map = SongPlanTests.map(duration: 56 * Self.bar, parts)
            map.layers = SoundLayers(
                drums: LayerReturnTests.layer(duration: 56 * Self.bar) {
                    Double($0) >= 32 * Self.bar && Double($0) < Self.at - 0.5 ? before : 0.75
                })
            return map
        }
        func step(_ map: SongMap) -> DrumEntrance.Entrance? {
            SongPlan(map: map, families: [], phraseBeats: 16).entering.first {
                abs($0.seconds - Self.at) < 0.01
            }
        }
        #expect(step(map(before: 0.75)) == nil)
        #expect(step(map(before: 0.5))?.comeback?.keepsLook == true)
        let frames = Self.direct(map(before: 0.5), lever: 1)
        let none = Self.direct(map(before: 0.5), lever: 0)
        #expect(Self.most(frames) { $0.burst } > 0.5)
        #expect(Self.most(frames) { $0.release } > Self.most(none) { $0.release } + 0.1)
        let held = frames.filter { $0.beats > -8 && $0.beats < 15 }
        #expect(held.allSatisfy { $0.changes == held[0].changes })
    }
}
