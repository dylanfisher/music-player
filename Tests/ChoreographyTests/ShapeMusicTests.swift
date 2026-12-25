import Analysis
import TestSupport
import Testing
import simd

@testable import Choreography

/// What the music does to the audio-reactive shapes (ADR 0260, wave 2): cymatics' mode, the
/// terrains' bands and low band, the flows' speed, the nova's timer, the streams' share and
/// the sub-flocks.
@Suite(.largeStack) struct ShapeMusicTests {
    static let dt: Float = 1.0 / 60

    /// `formation` held, stepped `frames` frames of `moment` as `configure` changes it by
    /// frame; returns each frame.
    static func run(
        _ formation: Formation, frames: Int, seed: UInt32 = 1,
        _ configure: (Int, inout ShapeDrive.Moment) -> Void = { _, _ in }
    ) -> (frames: [ShapeDrive.Frame], drive: ShapeDrive) {
        var drive = ShapeDrive(seed: seed)
        var out: [ShapeDrive.Frame] = []
        for frame in 0..<frames {
            var moment = ShapeDrive.Moment(dt: dt, formation: formation)
            moment.bpm = 120
            moment.isLocked = true
            configure(frame, &moment)
            out.append(drive.advance(moment, look: ShapeMix(formation.shapeKind)))
        }
        return (out, drive)
    }

    /// The variants of `kind` in a frame's mix, with their weights.
    static func variants(_ frame: ShapeDrive.Frame, _ kind: ShapeKind) -> [Float: Float] {
        var found: [Float: Float] = [:]
        for entry in [frame.mix.first, frame.mix.second] where entry.kind == kind {
            found[entry.variant, default: 0] += entry.weight
        }
        return found
    }

    /// Cymatics takes the lead voice's note as its mode, crossfading over a beat, and holds
    /// the last mode while no note is clear.
    @Test func cymaticsFollowsTheNoteAndHoldsWithoutOne() {
        let (frames, drive) = Self.run(.cymatics, frames: 240) { frame, moment in
            moment.note = frame < 60 ? 4 : (frame < 120 ? 9 : nil)
            // A phrase's downbeat with no note changes nothing.
            moment.phraseDownbeat = frame == 180
        }
        #expect(Self.variants(frames[59], .cymatics) == [4: 1])
        #expect(drive.variant(of: .cymatics) == 9)
        #expect(Self.variants(frames[239], .cymatics) == [9: 1])
        // The change from 4 to 9 shares the weight for at least a beat, 30 frames at 120 bpm.
        let fading = frames[60..<120].filter { Self.variants($0, .cymatics).count == 2 }.count
        #expect(fading >= 29, "\(fading) frames of crossfade")
        // No step of either weight is over 0.05 a frame.
        for (before, after) in zip(frames[59..<119], frames[60..<120]) {
            let now = Self.variants(after, .cymatics)[9] ?? 0
            let step = abs(now - (Self.variants(before, .cymatics)[9] ?? 0))
            #expect(step < 0.06)
        }
    }

    /// A new note waits a beat after the last change.
    @Test func cymaticsChangesAtMostOnceABeat() {
        let (frames, _) = Self.run(.cymatics, frames: 120) { frame, moment in
            moment.note = [1, 2, 3, 4][min(frame / 5, 3)]
        }
        var changes = 0
        var last: Set<Float> = []
        for frame in frames {
            let now = Set(Self.variants(frame, .cymatics).keys)
            if !last.isEmpty && !now.isSubset(of: last) { changes += 1 }
            last = now
        }
        // Two changes over two seconds, four beats: each fade takes a beat and the next waits.
        #expect(changes <= 3, "\(changes)")
    }

    /// The landscape reads the bands, rising fast and falling slower; the wave terrain reads
    /// the low band, and the bands for its pulls (ADR 0293); neither shows in a mix without
    /// them.
    @Test func theTerrainsFollowTheBands() {
        var bands = SIMD16<Float>.zero
        bands[3] = 0.8
        bands[12] = 0.4
        let (landscape, _) = Self.run(.landscape, frames: 60) { _, moment in moment.bands = bands }
        let last = landscape.last!.music
        #expect(abs(last.bands[3] - 0.8) < 0.01 && abs(last.bands[12] - 0.4) < 0.01)
        #expect(landscape[4].music.bands[3] > 0.5, "rises in 80 ms")
        #expect(last.extra == .zero)
        let (terrain, _) = Self.run(.waveTerrain, frames: 60) { _, moment in
            moment.bands = SIMD16(repeating: 0.6)
        }
        #expect(abs(terrain.last!.music.extra.w - 0.6) < 0.01)
        let heard = terrain.last!.music.bands
        #expect(abs(heard.min() - 0.6) < 0.01 && abs(heard.max() - 0.6) < 0.01)
        let (quiet, _) = Self.run(.waveTerrain, frames: 60)
        #expect(quiet.last!.music.extra.w == 0)
    }

    /// The attractor's speed rises with the intensity.
    @Test func theAttractorQuickensWithTheIntensity() {
        func speed(_ intensity: Float) -> Float {
            Self.run(.attractor, frames: 300) { _, moment in moment.intensity = intensity }
                .frames.last!.music.extra.y
        }
        #expect(abs(speed(0) - ShapeMusic.attractorSpeed) < 0.01)
        #expect(speed(1) > 0.7 && speed(1) > 3 * speed(0))
    }

    /// The attractor drifts to another type on a section's start, while it has another.
    @Test func theAttractorDriftsOnASection() {
        let (frames, drive) = Self.run(.attractor, frames: 120) { frame, moment in
            moment.sectionStart = frame == 30
        }
        let first = Self.variants(frames[29], .attractor)
        let types = ShapeDrive.variants(of: .attractor).count
        #expect(first.count == 1)
        #expect(Self.variants(frames[45], .attractor).count == min(types, 2))
        #expect((drive.variant(of: .attractor) != first.keys.first) == (types > 1))
    }

    /// The streams' share follows the onset rate, eased.
    @Test func theStreamsFollowTheOnsetRate() {
        func share(_ rate: Float) -> Float {
            Self.run(.fountain, frames: 900) { _, moment in moment.onsetRate = rate }
                .frames.last!.music.extra.z
        }
        #expect(abs(share(0) - ShapeMusic.streamShare) < 0.01)
        #expect(share(3) > 0.6 && share(6) > 0.95)
    }

    /// The fountain's jets draw their forces from the track's seed as it comes in (ADR 0283):
    /// the same seed draws the same jets, another seed others. Fails if `FountainJets.reseed`
    /// ignores the seed.
    @Test func theFountainsJetsAreTheSeeds() {
        func drawn(_ seed: UInt32) -> SIMD4<Float> {
            let frame = Self.run(.fountain, frames: 2, seed: seed).frames.last!.music
            return frame.jetShape + SIMD4(0, 0, 0, frame.jets.z)
        }
        #expect(drawn(3) == drawn(3))
        #expect(drawn(3) != drawn(4))
        #expect(drawn(3) != .zero)
    }

    /// The jets' body (ADR 0290) is drawn from the track's seed as the fountain comes in and
    /// wanders while it shows, a little each frame, within its ranges. Fails if
    /// `FountainJets.advance` stops the showing's clock (nothing wanders) or the body draws
    /// from the jets' stream.
    @Test func theJetsBodyIsTheSeedsAndWanders() {
        func bodies(_ seed: UInt32) -> [SIMD8<Float>] {
            Self.run(.fountain, frames: 1800, seed: seed).frames.map {
                SIMD8(lowHalf: $0.music.jetBody, highHalf: $0.music.jetBend)
            }
        }
        let one = bodies(3)
        #expect(one == bodies(3))
        #expect(one[1] != bodies(4)[1])
        var jets = FountainJets(seed: 3)
        jets.draw()
        #expect(
            Self.run(.fountain, frames: 2, seed: 3).frames.last!.music.jetShape
                == jets.drawn.shape)
        let entrain = one.map { $0[0] }
        let girth = one.map { $0[1] + 1 }
        #expect(entrain.allSatisfy { FountainJets.entrains.contains($0) })
        #expect(girth.allSatisfy { FountainJets.girths.contains($0) })
        #expect(entrain.max()! - entrain.min()! > 1e-3, "the entrainment never wandered")
        for (before, after) in zip(one.dropFirst(), one.dropFirst(2)) {
            #expect(abs(after[0] - before[0]) < 0.01)
        }
    }

    /// A terrain showing's bend (ADR 0289) is drawn from the track's seed over its whole
    /// range, as a force, not a preset: of 200 seeds, a share near each one's odds curls past
    /// a half-pipe (0.41) and a share stays under a quarter turn's trough (0.29); the same seed
    /// draws the same; and the bend shown eases to a new draw, never snapping to it. Fails if
    /// `TerrainBend.reseed` ignores the seed or the bend is shown as drawn.
    @Test func aTerrainsBendIsDrawnFromTheSeedAndEases() {
        func drawn(_ seed: UInt32) -> TerrainBend {
            var bend = TerrainBend(seed: seed)
            bend.draw()
            return bend
        }
        let bends = (1...200).map { drawn(UInt32($0)).drawn.bend }
        let curled = Float(bends.filter { $0 > .pi }.count) / Float(bends.count)
        let flat = Float(bends.filter { $0 < 0.5 * .pi }.count) / Float(bends.count)
        #expect(curled >= 0.3 && flat >= 0.2, "\(curled) curled, \(flat) nearly flat")
        #expect(drawn(7).drawn == drawn(7).drawn)
        var bend = TerrainBend()
        bend.pinned = .flat
        bend.pinned?.bend = 1.5 * .pi
        bend.advance(dt: 1.0 / 60, intensity: 0.5, build: 0, bass: 0)
        #expect(bend.bend.x > 0 && bend.bend.x < 0.01 * TerrainBend.bends.upperBound)
    }

    /// A terrain showing's pulls (ADR 0293) are drawn from the seed within their range and
    /// shown eased: the pulls shown start at the old rings' 0 and pass half the draw within
    /// 3 s of the 2.5 s ease, short of all of it. Fails if `draw` leaves the pulls out or
    /// `waves` doesn't carry them.
    @Test func aTerrainsPullsAreDrawnAndEase() {
        var bend = TerrainBend(seed: 7)
        bend.draw()
        let drawn = bend.drawn
        #expect(TerrainBend.pullRange.contains(drawn.pulls))
        #expect(bend.waves.z == 0)
        for _ in 0..<180 { bend.advance(dt: 1.0 / 60, intensity: 0.5, build: 0, bass: 0) }
        #expect(bend.waves.z > 0.5 * drawn.pulls && bend.waves.z < drawn.pulls)
    }

    /// Rain for a calm track while rain shows, a fountain otherwise.
    @Test func calmMusicGetsRain() {
        let calm = Self.run(.fountain, frames: 2) { _, moment in moment.calm = 0.8 }.drive
        let hard = Self.run(.fountain, frames: 2) { _, moment in moment.calm = 0.1 }.drive
        #expect(calm.variant(of: .fountain) == (ShapeDrive.rainShows ? 0 : 1))
        #expect(hard.variant(of: .fountain) == 1)
    }

    /// A nova starts on a kick, rises to its full shell and falls back to rest; a second kick
    /// within a bar starts none; a busy moment or quiet music starts none.
    @Test func aNovaFiresOnAKickNotTooOftenNorWhenBusy() {
        let kicks: Set<Int> = [10, 30, 150]
        let (frames, _) = Self.run(.nova, frames: 300) { frame, moment in
            moment.kicked = kicks.contains(frame)
            moment.drive = 0.8
        }
        let shell = frames.map(\.music.extra.x)
        let rest = ShapeMusic.novaRest
        #expect(abs(shell[9] - rest) < 1e-4)
        #expect(shell[10 + 21] > 0.95, "full in 0.35 s")
        // The kick at frame 30 is within a bar (120 frames) and starts nothing: it falls.
        #expect(shell[60] < shell[40])
        #expect(abs(shell[140] - rest) < 1e-4)
        #expect(shell[171] > 0.95)
        for (before, after) in zip(shell, shell.dropFirst()) { #expect(abs(after - before) < 0.1) }
        let busy = Self.run(.nova, frames: 60) { frame, moment in
            moment.kicked = frame == 10
            moment.drive = 0.8
            moment.busy = true
        }
        #expect(busy.frames.allSatisfy { abs($0.music.extra.x - rest) < 1e-4 })
        let quiet = Self.run(.nova, frames: 60) { frame, moment in moment.kicked = frame == 10 }
        #expect(quiet.frames.allSatisfy { abs($0.music.extra.x - rest) < 1e-4 })
    }

    /// The sub-flocks' count follows the arrangement's busyness, changes only on a bar's
    /// first beat, and no center moves 0.05 R in a frame across a merge or split.
    @Test func theSubFlocksFollowTheBusynessAndMergeSmoothly() {
        var flocks = SubFlocks(seed: 4)
        #expect(flocks.count == 3)
        var last = flocks.centers
        var counts: [Int] = []
        for frame in 0..<1200 {
            let busy: Float = frame < 400 ? 1 : (frame < 800 ? 0.5 : 0)
            let bar = frame % 120 == 0
            let before = flocks.count
            flocks.advance(dt: Self.dt, drive: 1, busy: busy, barBegan: bar)
            if flocks.count != before { #expect(bar) }
            counts.append(flocks.count)
            for (a, b) in zip(last, flocks.centers) {
                #expect(simd_distance(a, b) < 0.05, "frame \(frame)")
                #expect(simd_length(SIMD3(b.x, b.y, b.z)) < 0.7)
            }
            last = flocks.centers
        }
        #expect(counts[399] == 6 && counts[799] == 5, "\(counts[399]) \(counts[799])")
        #expect(counts[1199] == 3)
        // Merged: every slot sits on an active one once the merge is done.
        let centers = flocks.centers
        for slot in 3..<6 {
            #expect(centers[0..<3].contains { simd_distance($0, centers[slot]) < 1e-3 })
        }
    }

    /// The hysteresis holds a count at the edge of the next.
    @Test func theCountHoldsInsideItsHysteresis() {
        #expect(SubFlocks.count(for: 0.5, from: 4) == 4)
        #expect(SubFlocks.count(for: 0.55, from: 4) == 4)
        #expect(SubFlocks.count(for: 0.75, from: 4) == 5)
        #expect(SubFlocks.count(for: 0.2, from: 4) == 4)
        #expect(SubFlocks.count(for: 0.05, from: 4) == 3)
    }

    /// The same seed gives the same shapes' music and variants.
    @Test func theSameSeedGivesTheSame() {
        func run(_ seed: UInt32) -> [ShapeDrive.Frame] {
            Self.run(.subFlocks, frames: 600, seed: seed) { frame, moment in
                moment.arrangement = Float(frame % 300) / 300
                moment.barBegan = frame % 120 == 0
                moment.drive = 0.5
            }.frames
        }
        #expect(run(3) == run(3))
        #expect(run(3) != run(4))
    }

    /// Cymatics' note is the shape's lead's (rule 12): a clear melody's, the synth's clear
    /// motif's once it takes the shape at a section's start, the piano's strongest note once
    /// it is sure and takes the shape; none untapped or with no lead. Fails if the note comes
    /// from another channel's lead (`lead(of: .hue)` in `Director.shapeNote`), which the motif
    /// never leads.
    @Test func theShapesNoteComesFromItsLead() {
        var director = Director()
        var features = LiveFeatures(bands: .zero, level: 0.5, onsets: .zero, isTapped: true)
        #expect(director.shapeNote(features) == nil)
        /// The lead voice chooses again at a section's start from what `heard` gives.
        func section(_ heard: LiveFeatures) {
            _ = director.leadVoice.step(director.leadReports(heard), sectionStart: true, dt: 0)
        }
        // A clear melody, a line of sines ending on A4: its pitch class, 9. A held sine alone
        // is a drone, which the melody fades (ADR 0261).
        var melody = Melody()
        let line = CutsAndMelodyTests.line([392, 494, 523, 587, 659], last: 440)
        for heard in CutsAndMelodyTests.analyzed(3, line) {
            _ = melody.step(heard, dt: 1 / 60, inUse: false, perHour: 0)
        }
        director.melody = melody
        section(features)
        #expect(director.leadVoice.lead(of: .shape) == .melody)
        #expect(director.shapeNote(features) == 9)
        // The synth's motif over it: 659 Hz, an E, on the motif's log scale from 150 Hz to
        // 5 kHz.
        features.synth.motifConfidence = 0.9
        features.synth.motifFrequency = log(659.255 / 150) / log(5000 / 150)
        section(features)
        #expect(director.shapeNote(features) == 4)
        // The piano over both once it is sure: its strongest note, 84, a C.
        let piano = PianoKeysTests.heard(piano: 0.9)
        for _ in 0..<Int(60 * (PianoKeys.enterSeconds + 4 * PianoKeys.fadeSeconds)) {
            _ = director.step(features: piano, occupancy: nil, dt: 1 / 60, base: TuningValues())
        }
        var both = piano
        both.synth = features.synth
        section(both)
        #expect(director.leadVoice.lead(of: .shape) == .piano)
        #expect(director.shapeNote(both) == 0)
        #expect(director.shapeNote(.untapped) == nil)
    }

    /// With no voice taking the shape, cymatics' note is the director's own: the piano's
    /// newest note while its glints are in, else the synth's clear motif, else a clear
    /// melody's; none with none of them. Fails if the motif's note is the melody's (the motif
    /// branch dropped in `Director.ownNote`).
    @Test func theOwnNoteComesFromTheClearestVoice() {
        var director = Director()
        var features = LiveFeatures(bands: .zero, level: 0.5, onsets: .zero, isTapped: true)
        #expect(director.ownNote(features) == nil)
        var melody = Melody()
        let line = CutsAndMelodyTests.line([392, 494, 523, 587, 659], last: 440)
        for heard in CutsAndMelodyTests.analyzed(3, line) {
            _ = melody.step(heard, dt: 1 / 60, inUse: false, perHour: 0)
        }
        director.melody = melody
        #expect(director.ownNote(features) == 9)
        features.synth.motifConfidence = 0.9
        features.synth.motifFrequency = log(659.255 / 150) / log(5000 / 150)
        #expect(director.ownNote(features) == 4)
        let piano = PianoKeysTests.heard(piano: 0.9)
        for _ in 0..<Int(60 * (PianoKeys.enterSeconds + 4 * PianoKeys.fadeSeconds)) {
            _ = director.step(features: piano, occupancy: nil, dt: 1 / 60, base: TuningValues())
        }
        var both = piano
        both.synth = features.synth
        #expect(director.ownNote(both) == 0)
        #expect(director.ownNote(.untapped) == nil)
    }

    /// A key that isn't a number, or off the keyboard the analysis hears, is no lead's note:
    /// a follow that took one would hold it for good. Fails without the keyboard's guard
    /// (`return key` in `Director.leadKey`).
    @Test func aKeyOffTheKeyboardIsNoNote() {
        let director = Director()
        var features = LiveFeatures(bands: .zero, level: 0.5, onsets: .zero, isTapped: true)
        features.synth.motifFrequency = 0.5
        #expect(director.leadKey(.motif, features) != nil)
        for frequency: Float in [.nan, .infinity, -.infinity, 1.2] {
            features.synth.motifFrequency = frequency
            #expect(director.leadKey(.motif, features) == nil, "\(frequency)")
        }
    }

    /// With no note from the shape's lead, cymatics takes the director's own note at its old
    /// pace, a beat, even while the lead's pull eases; the lead's own note keeps the lead's
    /// pace. Fails if the fallback takes the lead's pace (`(own, fast)` in
    /// `Director.cymaticsNote`).
    @Test func cymaticsFallsBackAtTheOldPace() {
        #expect(Director.cymaticsNote(led: nil, own: 5, fast: false) == (5, true))
        #expect(Director.cymaticsNote(led: 3, own: 5, fast: false) == (3, false))
        #expect(Director.cymaticsNote(led: 3, own: 5, fast: true) == (3, true))
    }

    /// A nova is the shape's own motion, never an event's (rule 3): on hard techno a held nova
    /// bursts on kicks, and the director's bursts, comets and shocks are the same as under a
    /// held sphere.
    @Test func aNovaTouchesNoEvent() {
        func run(_ formation: Formation) -> (events: [SIMD3<Float>], shell: Float) {
            var director = Director()
            var base = TuningValues()
            base[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            // Which big impact a moment gets goes by the look (ADR 0563).
            for lever in [Tune.slam, .chainDetonation, .collision, .snap, .flyby] {
                base[lever] = 0
            }
            var shaping = AudioShaping()
            var events: [SIMD3<Float>] = []
            var shell: Float = 0
            for index in 0..<1200 {
                let features = shaping.features(
                    live: DirectorTests.hard(Double(index) / 60), mode: .live,
                    smoothingSeconds: 0.3, dt: 1.0 / 60)
                let direction = director.step(
                    features: features, occupancy: 0.15, dt: 1.0 / 60, base: base)
                events.append(SIMD3(direction.burst, direction.comet, direction.shock))
                shell = max(shell, direction.shapeMusic.extra.x)
            }
            return (events, shell)
        }
        let nova = run(.nova)
        let sphere = run(.sphere)
        #expect(nova.shell > 0.9, "no nova fired: \(nova.shell)")
        #expect(sphere.shell == 0)
        #expect(nova.events == sphere.events)
    }

    /// On hard techno a held nova's shell swings wider than a held sphere's pump: it falls
    /// back between kicks, so each burst reads as one.
    @Test func aNovaSwingsWiderThanTheSpherePumps() {
        func swing(_ formation: Formation) -> Float {
            var director = Director()
            var base = TuningValues()
            base[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            var shaping = AudioShaping()
            var radii: [Float] = []
            for index in 0..<1800 {
                let features = shaping.features(
                    live: DirectorTests.hard(Double(index) / 60), mode: .live,
                    smoothingSeconds: 0.3, dt: 1.0 / 60)
                let direction = director.step(
                    features: features, occupancy: 0.15, dt: 1.0 / 60, base: base)
                guard index >= 1200 else { continue }
                radii.append(
                    formation == .nova
                        ? ShapeKind.novaRadius(direction.shapeMusic.extra.x)
                        : ShapeKind.sphereRadii.rest
                            + ShapeKind.sphereRadii.pump * direction.shapeParams.z)
            }
            return radii.max()! - radii.min()!
        }
        let nova = swing(.nova)
        let sphere = swing(.sphere)
        print("SWING nova \(nova) R, sphere \(sphere) R")
        #expect(nova > sphere, "nova \(nova) R, sphere \(sphere) R")
    }
}
