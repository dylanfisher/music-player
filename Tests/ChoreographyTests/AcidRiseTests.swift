import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The flock's texture, hue, light and the melody's path following an acid line's filter
/// (`AcidRise`, ADR 0465).
struct AcidRiseTests {
    static let dt: Float = 1.0 / 60

    /// The rise over 8 s of a resonant line whose filter sweeps from `from` to `to`, a sample
    /// a second, at Acid Rise `lever`, and the direction it gives at its end.
    static func sweep(from: Float, to: Float, lever: Float = 1)
        -> (rises: [Float], direction: Direction)
    {
        var acid = AcidRise()
        var synth = SynthFeatures.zero
        synth.acidResonance = 0.6
        synth.acidTravel = 1
        synth.acidSweepVelocity = (to - from) / 8 / 0.65
        var rises: [Float] = []
        for index in 0..<(8 * 60) {
            synth.acidFrequency = from + (to - from) * Float(index) / (8 * 60)
            acid.step(synth, lever: lever, dt: dt)
            if index % 60 == 59 { rises.append(acid.rise) }
        }
        var direction = Direction(base: TuningValues())
        acid.apply(to: &direction, seconds: 8)
        return (rises, direction)
    }

    /// The direction after `seconds` of a line held with its filter at `open` and resonance
    /// `resonance`, at Acid Rise `lever`.
    static func held(
        open: Float, resonance: Float = 0.6, lever: Float = 1, seconds: Float = 4,
        sweep: SweepReading = .none
    ) -> (acid: AcidRise, direction: Direction) {
        var acid = AcidRise()
        var synth = SynthFeatures.zero
        synth.acidResonance = resonance
        synth.acidTravel = 1
        synth.acidFrequency = open
        for _ in 0..<Int(seconds * 60) { acid.step(synth, sweep: sweep, lever: lever, dt: dt) }
        var direction = Direction(base: TuningValues())
        acid.apply(to: &direction, seconds: seconds)
        return (acid, direction)
    }

    /// The rise climbs with a rising sweep and falls with a falling one; the light gains by
    /// 0.2 of the rise, and the white-hot threshold falls by its share in the top third.
    @Test func theRiseFollowsTheSweep() {
        let still = Direction(base: TuningValues())
        let up = Self.sweep(from: 0.1, to: 0.9)
        let down = Self.sweep(from: 0.9, to: 0.1)
        #expect(zip(up.rises, up.rises.dropFirst()).allSatisfy { $1 > $0 })
        #expect(zip(down.rises.dropFirst(), down.rises.dropFirst(2)).allSatisfy { $1 < $0 })
        #expect(up.rises.last! > 0.8 && down.rises.last! < 0.2)
        let rise = up.rises.last!
        #expect(up.direction.light == still.light * (1 + 0.2 * rise))
        #expect(up.direction.whiteHot == still.whiteHot - 0.15 * AcidRise.whiteHotShare(rise))
        #expect(down.direction.whiteHot == still.whiteHot)
        #expect(AcidRise.whiteHotShare(2.0 / 3) == 0 && AcidRise.whiteHotShare(1) == 1)
    }

    /// At Acid Rise 0, or with no resonance to hear, nothing moves.
    @Test func atZeroOrWithNoLineNothingMoves() {
        let still = Direction(base: TuningValues())
        let off = Self.sweep(from: 0.1, to: 0.9, lever: 0)
        #expect(off.rises.allSatisfy { $0 == 0 })
        #expect(off.direction == still)
        var synth = SynthFeatures.zero
        synth.acidFrequency = 0.9
        #expect(AcidRise.target(synth, lever: 1) == 0)
        #expect(Self.held(open: 0.9, resonance: 0).direction == still)
        #expect(Self.held(open: 0.9, lever: 0).direction == still)
    }

    /// The line leads the hue through the lead voice, and keeps it as a melody comes in,
    /// where it is heard as an acid line, and the hue goes to its filter's; a tone that rings and
    /// stays where it is leads nothing, nor does a line at Acid Rise 0.
    @Test(.largeStack) func theLineTakesTheHueAsALead() {
        func played(travel: Float, lever: Double = 1, open: Float = 1) -> (
            lead: LeadVoice.Driver?, hue: Float
        ) {
            var base = TuningValues()
            base[.acidRise] = lever
            // A scheme can place cool and hot close together.
            base[.colorSchemes] = 0
            var director = Director(seed: 3)
            director.startTrack(nil, seed: 3)
            var hue: Float = 0
            LeadVoiceTests.play(&director, to: 40, base: base) { seconds in
                // The melody comes in with the line heard, since a lead holds while it is sure.
                var features = LeadVoiceTests.wandering(seconds)
                if seconds < 10 { features.melody.confidence = 0 }
                features.synth.acidResonance = 1
                features.synth.acidFrequency = open
                features.synth.acidTravel = travel
                return features
            } each: { _, direction, _ in
                hue = direction.baseHue
            }
            return (director.leadVoice.lead(of: .hue), hue)
        }
        let open = played(travel: 1)
        let closed = played(travel: 1, open: 0)
        #expect(open.lead == .acid && closed.lead == .acid)
        #expect(abs(KeyHue.wrapped(open.hue - closed.hue)) > 0.1, "\(open), \(closed)")
        #expect(played(travel: 0).lead == .melody)
        #expect(played(travel: 1, lever: 0).lead == .melody)
    }

    /// An open filter with its resonance heard makes the turbulence finer and faster; a closed one
    /// leaves it; a wider sweep swings the texture further. The hue is the lead voice's to give.
    @Test func anOpenFilterTurnsTheTexture() {
        let still = Direction(base: TuningValues())
        let open = Self.held(open: 0.9).direction
        let closed = Self.held(open: 0).direction
        #expect(open.flowScale > still.flowScale * 1.3)
        #expect(open.flowSpeed > still.flowSpeed * 1.3)
        #expect(closed.flowScale == still.flowScale && closed.flowSpeed == still.flowSpeed)
        #expect(open.baseHue == still.baseHue && closed.light == still.light)
        var wide = SweepReading.none
        wide.extentOctaves = 2
        let swept = Self.held(open: 0.9, sweep: wide).direction
        #expect(swept.flowScale > open.flowScale && swept.flowSpeed > open.flowSpeed)
    }

    /// The white-hot threshold holds through the lower two thirds of the rise.
    @Test func theWhiteHotFallsOnlyInTheTopThird() {
        let still = Direction(base: TuningValues())
        let middle = Self.held(open: 0.6, resonance: 1)
        #expect(middle.acid.rise > 0.55 && middle.acid.rise < 2.0 / 3)
        #expect(middle.direction.whiteHot == still.whiteHot)
        #expect(middle.direction.light > still.light)
        let top = Self.held(open: 1, resonance: 1).direction
        #expect(top.whiteHot < still.whiteHot - 0.1)
    }

    /// While the line is heard it takes the melody's path, its point higher as the filter
    /// opens; the melody's weight eases out to rest first, so the two never sum.
    @Test func theLineTakesTheMelodysPath() {
        let low = Self.held(open: 0.2).direction
        let high = Self.held(open: 0.8).direction
        #expect(low.acidPath && high.acidPath)
        #expect(high.melodyPath.y > low.melodyPath.y)
        #expect(abs(high.melodyPath.y - MelodyPath.rise * 0.6) < 0.01)
        #expect(high.melodyPath.w > 0.9)
        var acid = AcidRise()
        var synth = SynthFeatures.zero
        synth.acidResonance = 0.6
        synth.acidTravel = 1
        synth.acidFrequency = 0.8
        let melody = SIMD4<Float>(0.5, -0.3, 0, 0.8)
        var weights: [Float] = []
        for index in 0..<(4 * 60) {
            acid.step(synth, lever: 1, dt: Self.dt)
            var direction = Direction(base: TuningValues())
            direction.melodyPath = melody
            acid.apply(to: &direction, seconds: Float(index) * Self.dt)
            if !direction.acidPath {
                let path = direction.melodyPath
                #expect(path.x == melody.x && path.y == melody.y && path.z == melody.z)
            }
            weights.append(direction.melodyPath.w)
        }
        let rest = weights.indices.min { weights[$0] < weights[$1] }!
        #expect(weights[rest] < 0.02)
        #expect(weights[..<rest].allSatisfy { $0 <= melody.w })
    }

    /// A line coming in at once, then its filter closing at once, moves every value it answers
    /// a little each frame, never a jump.
    @Test func nothingJumps() {
        var acid = AcidRise()
        var wide = SweepReading.none
        wide.extentOctaves = 2
        var last: Direction?
        var steps = SIMD3<Float>.zero
        for index in 0..<(6 * 60) {
            var synth = SynthFeatures.zero
            if index >= 60 {
                synth.acidResonance = 1
                synth.acidTravel = 1
                synth.acidFrequency = index < 3 * 60 ? 1 : 0
            }
            acid.step(synth, sweep: wide, lever: 1, dt: Self.dt)
            var direction = Direction(base: TuningValues())
            direction.melodyPath = SIMD4(0.5, -0.3, 0, 0.8)
            acid.apply(to: &direction, seconds: Float(index) * Self.dt)
            if let last {
                steps = pointwiseMax(
                    steps,
                    SIMD3(
                        abs(direction.flowScale - last.flowScale),
                        abs(direction.light - last.light),
                        abs(direction.melodyPath.w - last.melodyPath.w)))
            }
            last = direction
        }
        #expect(steps.x > 0 && steps.x < 0.04)
        #expect(steps.y > 0 && steps.y < 0.02)
        #expect(steps.z > 0 && steps.z < 0.05)
    }

    /// A course of 120 s whose line opens from 0.2 to 0.9 over the first 90 s and holds,
    /// heard throughout: its low about 0.27, its high 0.9.
    static let building = Course(
        values: (0..<120).map { 0.2 + 0.7 * min(Float($0) / 90, 1) },
        heard: [Bool](repeating: true, count: 120), heldSeconds: 4, durationSeconds: 120)!

    /// The rise after `seconds` held at the filter's `open`, read `at` into the track of
    /// `course`, bars of 2 s.
    static func coursed(open: Float, at: Double, course: Course?, seconds: Float = 8) -> AcidRise {
        var acid = AcidRise()
        var synth = SynthFeatures.zero
        synth.acidResonance = 0.6
        synth.acidTravel = 1
        synth.acidFrequency = open
        for index in 0..<Int(seconds * 60) {
            acid.step(
                synth, course: course, at: at + Double(index) * Double(dt), barSeconds: 2,
                lever: 1, dt: dt)
        }
        return acid
    }

    /// With the course, a filter 0.4 open early in a track that opens much further later is a
    /// small rise, and the course's high at its peak a whole one, where the live scale alone
    /// gives each its own openness. Fails without the course's scale.
    @Test func theCourseScalesTheRiseToTheTrack() {
        let early = Self.coursed(open: 0.4, at: 4, course: Self.building).rise
        let live = Self.coursed(open: 0.4, at: 4, course: nil).rise
        #expect(abs(live - 0.4) < 0.01)
        #expect(early < 0.6 * live, "\(early) against \(live)")
        let peak = Self.coursed(open: 0.9, at: 100, course: Self.building).rise
        #expect(peak > 0.99, "\(peak)")
        #expect(Self.coursed(open: 0.9, at: 100, course: nil).rise < 0.91)
    }

    /// With the live values held, the long term builds the rise across the course's slow
    /// opening, a bar ahead of where it stands. Fails without the long term.
    @Test func theLongTermBuildsOverTheCourse() {
        var acid = AcidRise()
        var synth = SynthFeatures.zero
        synth.acidResonance = 0.6
        synth.acidTravel = 1
        synth.acidFrequency = 0.6
        var rises: [Float] = []
        for index in 0..<(100 * 60) {
            acid.step(
                synth, course: Self.building, at: Double(index) * Double(Self.dt), barSeconds: 2,
                lever: 1, dt: Self.dt)
            if index % (20 * 60) == 20 * 60 - 1 { rises.append(acid.rise) }
        }
        #expect(zip(rises, rises.dropFirst()).allSatisfy { $1 > $0 + 0.02 }, "\(rises)")
        #expect(rises.last! - rises.first! > 0.25, "\(rises)")
    }

    /// With no course the rise is exactly the live one, step for step, whatever the position.
    @Test func withNoCourseTheRiseIsTheLiveOne() {
        var plain = AcidRise()
        var placed = AcidRise()
        var synth = SynthFeatures.zero
        synth.acidResonance = 0.3
        synth.acidTravel = 1
        for index in 0..<(4 * 60) {
            synth.acidFrequency = Float(index % 97) / 97
            synth.acidSweepVelocity = Float(index % 13) / 13 - 0.5
            plain.step(synth, lever: 0.7, dt: Self.dt)
            placed.step(
                synth, course: nil, at: 37 + Double(index), barSeconds: 1.7, lever: 0.7,
                dt: Self.dt)
            #expect(placed.rise == plain.rise && placed.texture == plain.texture)
        }
        var once = AcidRise()
        once.step(synth, lever: 0.7, dt: Self.dt)
        #expect(
            once.rise == AcidRise.target(synth, lever: 0.7) * SongCues.share(Self.dt, 0.25))
    }

    /// A course arriving mid-track, as the map does, eases the rise from the live scale to the
    /// course's over a bar, never a jump. Fails if the course's scale is taken at once.
    @Test func nothingJumpsWhenTheMapArrives() {
        var acid = AcidRise()
        var synth = SynthFeatures.zero
        synth.acidResonance = 0.6
        synth.acidTravel = 1
        synth.acidFrequency = 0.5
        var step: Float = 0
        var last: Float?
        for index in 0..<(10 * 60) {
            let seconds = 20 + Double(index) * Double(Self.dt)
            acid.step(
                synth, course: index < 4 * 60 ? nil : Self.building, at: seconds, barSeconds: 2,
                lever: 1, dt: Self.dt)
            if let last, index > 4 * 60 - 2 { step = max(step, abs(acid.rise - last)) }
            last = acid.rise
        }
        #expect(abs(acid.rise - 0.5) > 0.1, "\(acid.rise)")
        #expect(step < 0.01, "\(step)")
    }
}
