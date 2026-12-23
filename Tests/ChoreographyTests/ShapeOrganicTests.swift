import Foundation
import Testing

@testable import Choreography

/// The organic treatment's values (ADR 0276): drawn per showing from the seed, eased within
/// it, held in their ranges, and none of it for a look the treatment leaves alone.
@Suite struct ShapeOrganicTests {
    static let fps: Float = 60
    /// The knobs a showing draws freely and the shader reads: size and off-center are set by
    /// the view, and the coil's windings and clumping wait for the coil family.
    static let tuned = ShapeOrganic.Knob.allCases.filter {
        ![.size, .offCenter, .coilRadius, .coilTurns, .loopRadius, .loops, .clumping].contains($0)
    }

    /// Music that changes every frame: intensity, calm and bass on their own slow waves,
    /// with a kick every half second.
    static func moment(_ index: Int, dt: Float) -> ShapeOrganic.Moment {
        let t = Float(index) * dt
        return ShapeOrganic.Moment(
            dt: dt, intensity: 0.5 + 0.5 * sin(t * 0.9), calm: 0.5 + 0.5 * sin(t * 0.37 + 1),
            kicked: Int(t * 2) != Int((t - dt) * 2), bass: 0.5 + 0.5 * sin(t * 1.7 + 2))
    }

    /// The first showing of `formation` drawn from `seed`, stepped `seconds` of the music.
    static func showing(
        _ formation: Formation, seed: UInt32, seconds: Float = 0.5, fps: Float = fps
    ) -> ShapeOrganic {
        var organic = ShapeOrganic(seed: seed)
        organic.draw(for: formation)
        for index in 0..<Int(seconds * fps) {
            _ = organic.advance(moment(index, dt: 1 / fps), formation: formation)
        }
        return organic
    }

    @Test func aLookItLeavesAloneGetsNone() {
        var organic = ShapeOrganic(seed: 3)
        organic.draw(for: .takeover)
        #expect(organic.advance(Self.moment(0, dt: 1 / 60), formation: .takeover) == .legacy)
        var off = ShapeOrganic(seed: 3)
        off.isOn = false
        off.draw(for: .helix)
        #expect(off.advance(Self.moment(0, dt: 1 / 60), formation: .helix) == .legacy)
    }

    /// Stepped before any showing is drawn, as the director steps it from its first frame,
    /// it sends no treatment: it has no values yet.
    @Test func itSendsNoneBeforeItsFirstDraw() {
        var organic = ShapeOrganic(seed: 2)
        for index in 0..<60 {
            #expect(organic.advance(Self.moment(index, dt: 1 / 60), formation: .helix) == .legacy)
        }
    }

    /// The shapes held by places are left alone, so they draw as they did without it: the
    /// attractor, now that the tunnel's walls (ADR 0352) take the treatment.
    @Test func aShapeOfPlacesIsLeftAlone() {
        let formation = Formation.attractor
        var organic = ShapeOrganic(seed: 4)
        organic.draw(for: formation)
        for index in 0..<120 {
            #expect(
                organic.advance(Self.moment(index, dt: 1 / 60), formation: formation) == .legacy)
        }
    }

    /// A hard track's quiet stretch holds a field form present (ADR 0359): its intensity at
    /// 0, a field form's prominence stays at `hardProminence` or over, where on a calm track's
    /// hardness, or on intense hard music, it moves as before, bit for bit, and an older
    /// formation's is left as it was.
    @Test func hardMusicHoldsAFieldFormPresent() {
        func prominences(
            _ formation: Formation, seed: UInt32, hardness: Float, intensity: Float = 0
        ) -> [Float] {
            var organic = ShapeOrganic(seed: seed)
            organic.draw(for: formation)
            return (0..<Int(60 * Self.fps)).map { index in
                let moment = ShapeOrganic.Moment(
                    dt: 1 / Self.fps, intensity: intensity, calm: 0.02, hardness: hardness)
                return organic.advance(moment, formation: formation).a.x
            }
        }
        var lowest: Float = 1
        for seed in UInt32(1)...8 {
            for formation in [Formation.mirror, .tunnel, .nova] {
                lowest = min(lowest, prominences(formation, seed: seed, hardness: 0.5).min()!)
                #expect(
                    prominences(formation, seed: seed, hardness: 0.25)
                        == prominences(formation, seed: seed, hardness: 0))
                #expect(
                    prominences(formation, seed: seed, hardness: 0.5, intensity: 0.7)
                        == prominences(formation, seed: seed, hardness: 0, intensity: 0.7))
            }
            #expect(
                prominences(.lattice, seed: seed, hardness: 0.5)
                    == prominences(.lattice, seed: seed, hardness: 0))
        }
        #expect(lowest >= ShapeOrganic.hardProminence - 1e-4, "lowest \(lowest)")
        let soft = (UInt32(1)...8).map { prominences(.tunnel, seed: $0, hardness: 0).min()! }
        #expect(soft.min()! < 0.5, "without the hold the prominence wanders to \(soft.min()!)")
    }

    /// On calm music Form Clarity narrows the knot's and the strip's stream (ADR 0513): more of
    /// the flock on the form, more of that tight and the rest closer round it, short of the
    /// ranges' ends, and in slowly. On hard music, or for another form, it moves nothing.
    @Test func calmMusicNarrowsTheKnotAndTheStrip() {
        func frames(_ formation: Formation, calm: Float, clarity: Float) -> [ShapeOrganic.Frame] {
            var organic = ShapeOrganic(seed: 7)
            organic.draw(for: formation)
            return (0..<Int(30 * Self.fps)).map { _ in
                let moment = ShapeOrganic.Moment(
                    dt: 1 / Self.fps, intensity: 0.2, calm: calm, clarity: clarity)
                return organic.advance(moment, formation: formation)
            }
        }
        for formation in [Formation.torusKnot, .mobius] {
            let (wide, narrow) = (
                frames(formation, calm: 0.8, clarity: 0), frames(formation, calm: 0.8, clarity: 1)
            )
            let (was, now) = (wide.last!.a, narrow.last!.a)
            #expect(now.x > was.x + 0.2 && now.x < 0.95, "\(formation): \(was) to \(now)")
            #expect(now.y >= was.y && now.y < 0.4)
            #expect(
                now.z <= was.z && now.w < was.w && now.w > 0.1, "\(formation): \(was) to \(now)")
            #expect(abs(narrow[6].a.x - wide[6].a.x) < 0.05)
            #expect(
                frames(formation, calm: 0.05, clarity: 1)
                    == frames(formation, calm: 0.05, clarity: 0))
        }
        #expect(frames(.helix, calm: 0.8, clarity: 1) == frames(.helix, calm: 0.8, clarity: 0))
        // The tunnel's walls hold more of the flock too, and less of it than the figures do.
        let (loose, held) = (
            frames(.tunnel, calm: 0.8, clarity: 0).last!.a.x,
            frames(.tunnel, calm: 0.8, clarity: 1).last!.a.x
        )
        #expect(held > loose + 0.15 && held < frames(.torusKnot, calm: 0.8, clarity: 1).last!.a.x)
    }

    /// On a hard track's quiet stretch the camera stands farther out from the mirror (ADR 0513),
    /// in one slow move, and comes back in after it; another form's camera stays.
    @Test func theCameraStandsBackFromTheMirrorOnAQuietStretch() {
        func radii(_ formation: Formation, rests: Bool) -> [Float] {
            var organic = ShapeOrganic(seed: 7)
            organic.heldView = .oblique
            organic.draw(for: formation)
            var cuts = CameraCuts(seed: 3)
            return (0..<Int(80 * Self.fps)).map { index in
                let quiet = rests && index < Int(40 * Self.fps)
                _ = cuts.step(
                    dt: 1 / Self.fps, moment: CameraCuts.Moment(hold: quiet ? 1 : 0), rate: 0)
                let moment = ShapeOrganic.Moment(
                    dt: 1 / Self.fps, intensity: 0.1, hardness: 0.9, still: cuts.still)
                return organic.advance(moment, formation: formation).formRadii
            }
        }
        let (near, far) = (radii(.mirror, rests: false), radii(.mirror, rests: true))
        let top = Int(40 * Self.fps) - 1
        #expect(abs(far[top] - near[top] - ShapeOrganic.restRadii) < 0.02, "\(far[top])")
        #expect(abs(far.last! - near.last!) < 0.02, "\(far.last!)")
        #expect(zip(far, far.dropFirst()).allSatisfy { abs($1 - $0) * Self.fps < 0.06 })
        #expect(radii(.nova, rests: false) == radii(.nova, rests: true))
    }

    /// Only a field form grows and stands off center: a shape of places, here the columns,
    /// keeps its size and its center whatever its view.
    @Test func onlyAFieldFormGrowsOrStandsOffCenter() {
        for seed in UInt32(1)...12 {
            var organic = ShapeOrganic(seed: seed)
            organic.draw(for: .columns)
            var frame = ShapeOrganic.Frame.legacy
            for index in 0..<120 {
                frame = organic.advance(Self.moment(index, dt: 1 / 60), formation: .columns)
            }
            #expect(frame.size == 1 && frame.f.x == 0 && frame.f.y == 0 && frame.f.z == 0)
        }
    }

    /// Where the form stands is drawn once a showing: its values' redraws every 45 to 90 s
    /// don't move it across the frame.
    @Test func whereTheFormStandsHoldsThroughARedraw() {
        var organic = ShapeOrganic(seed: 6)
        organic.heldView = .crossing
        organic.draw(for: .helix)
        var ways: [SIMD3<Float>] = []
        for index in 0..<Int(200 * Self.fps) {
            let f = organic.advance(Self.moment(index, dt: 1 / Self.fps), formation: .helix).f
            let at = SIMD3(f.x, f.y, f.z)
            if index % 600 == 599 { ways.append(at / (at * at).sum().squareRoot()) }
        }
        for way in ways { #expect(((way - ways[0]) * (way - ways[0])).sum() < 1e-6, "\(ways)") }
    }

    /// While a field form is still in the mix, fading out under a look the treatment leaves
    /// alone, the treatment stays, so the form never falls back to its places.
    @Test func itStaysWhileAFieldFormFades() {
        var organic = Self.showing(.helix, seed: 5)
        var frame = ShapeOrganic.Frame.legacy
        for index in 0..<240 {
            frame = organic.advance(
                Self.moment(index, dt: 1 / 60), formation: .ribbons,
                mix: ShapeMix(strongestOf: [.init(kind: .helix, variant: 2, weight: 0.3)]))
        }
        #expect(frame.a.x > 0)
    }

    /// Leaving a shape for a look it leaves alone, the treatment eases out over a second
    /// instead of snapping the shape crisp, and then is none.
    @Test func itEasesOutAsTheShapeGoes() {
        var organic = Self.showing(.helix, seed: 5)
        let before = organic.advance(Self.moment(30, dt: 1 / 60), formation: .helix).a.x
        var frame = ShapeOrganic.Frame.legacy
        for index in 0..<30 {
            frame = organic.advance(Self.moment(index, dt: 1 / 60), formation: .ribbons)
        }
        #expect(frame.a.x > 0.3 * before && frame.a.x < 0.7 * before, "\(frame.a.x) of \(before)")
        for index in 0..<31 {
            frame = organic.advance(Self.moment(index, dt: 1 / 60), formation: .ribbons)
        }
        #expect(frame == .legacy)
    }

    /// Over 20 seeds, an object and a field each, three minutes of changing music, every value
    /// stays in its range and moves no faster than its pace, across redraws.
    @Test(arguments: [Formation.helix, .sheets])
    func everyValueStaysInItsRangeAndEases(_ formation: Formation) {
        let character = formation.organicCharacter!
        for seed in UInt32(1)...20 {
            var organic = ShapeOrganic(seed: seed)
            organic.draw(for: formation)
            _ = organic.advance(Self.moment(0, dt: 1 / Self.fps), formation: formation)
            var last = organic.shown
            for index in 1..<Int(180 * Self.fps) {
                _ = organic.advance(Self.moment(index, dt: 1 / Self.fps), formation: formation)
                for knob in ShapeOrganic.Knob.allCases {
                    let range = ShapeOrganic.range(knob, character)
                    let value = organic.shown[knob.rawValue]
                    #expect(range.contains(value), "\(knob) \(value) on seed \(seed)")
                    let most = ShapeOrganic.spansPerSecond * (range.upperBound - range.lowerBound)
                    let step = abs(value - last[knob.rawValue]) * Self.fps
                    #expect(step <= most * 1.001, "\(knob) jumped \(step) a second on \(seed)")
                }
                last = organic.shown
            }
        }
    }

    /// Showings drawn from 32 seeds spread over most of each range, and two seeds' showings
    /// differ in most of their values. The drawn values: the music then moves some of them
    /// further, calm slowing the flow, for one.
    @Test(arguments: [Formation.helix, .sheets])
    func showingsSpreadWide(_ formation: Formation) {
        let character = formation.organicCharacter!
        let showings = (UInt32(1)...32).map { Self.showing(formation, seed: $0).drawn }
        for knob in Self.tuned {
            let range = ShapeOrganic.range(knob, character)
            let span = range.upperBound - range.lowerBound
            guard span > 0 else { continue }
            let values = showings.map { $0[knob.rawValue] }
            let spread = (values.max()! - values.min()!) / span
            #expect(spread > 0.5, "\(knob) spreads \(spread) of its range")
        }
        let first = Self.showing(formation, seed: 1).drawn
        let second = Self.showing(formation, seed: 2).drawn
        let differ = Self.tuned.filter { knob in
            let range = ShapeOrganic.range(knob, character)
            let span = range.upperBound - range.lowerBound
            return span > 0 && abs(first[knob.rawValue] - second[knob.rawValue]) > 0.15 * span
        }
        #expect(differ.count >= Self.tuned.count / 2, "\(differ)")
    }

    /// Stepped at 30 and at 120 frames a second over the same 20 s, the values end close.
    @Test func itIsFrameRateIndependent() {
        let slow = Self.showing(.helix, seed: 9, seconds: 20, fps: 30).shown
        let fast = Self.showing(.helix, seed: 9, seconds: 20, fps: 120).shown
        for knob in Self.tuned {
            let range = ShapeOrganic.range(knob, .object)
            let span = range.upperBound - range.lowerBound
            let gap = abs(slow[knob.rawValue] - fast[knob.rawValue]) / span
            #expect(gap < 0.03, "\(knob) differs by \(gap) of its range")
        }
    }

    /// The most the shape's size and the form's place, in shape radii, move in a frame over
    /// 12 seeds, while a look of `from` crossfades over a second into a look of `to`, a fresh
    /// showing drawn for it, as `ShapeDrive` steps it.
    static func largestSteps(from: Formation, to: Formation) -> (size: Float, center: Float) {
        var most: (size: Float, center: Float) = (0, 0)
        for seed in UInt32(1)...12 {
            var organic = ShapeOrganic(seed: seed)
            organic.draw(for: from)
            var last: ShapeOrganic.Frame?
            for index in 0..<Int(6 * Self.fps) {
                let t = min(max(Float(index) / Self.fps - 2, 0), 1)
                if index == Int(2 * Self.fps) { organic.draw(for: to) }
                let mix = ShapeMix(strongestOf: [
                    .init(kind: from.shapeKind, variant: 0, weight: 1 - t),
                    .init(kind: to.shapeKind, variant: 0, weight: t),
                ])
                let frame = organic.advance(
                    Self.moment(index, dt: 1 / Self.fps),
                    formation: index < Int(2 * Self.fps) ? from : to, mix: mix)
                if let last {
                    let moved =
                        SIMD3(frame.f.x, frame.f.y, frame.f.z)
                        - SIMD3(last.f.x, last.f.y, last.f.z)
                    most.size = max(most.size, abs(frame.size - last.size))
                    most.center = max(most.center, (moved * moved).sum().squareRoot())
                }
                last = frame
            }
        }
        return most
    }

    /// The form's size and place ease through a change of look: leaving a field form for a
    /// shape of places, a field, another field form, and arriving from an object of places.
    /// At 60 frames a second neither moves more than 0.02 of a shape radius in a frame.
    @Test(arguments: [
        (Formation.helix, Formation.tunnel), (.helix, .sphere), (.columns, .helix),
        (.helix, .sheets),
    ])
    func theFormsSizeAndPlaceEaseThroughAChangeOfLook(_ from: Formation, _ to: Formation) {
        let most = Self.largestSteps(from: from, to: to)
        #expect(most.size < 0.02 && most.center < 0.02, "\(from) to \(to): \(most)")
    }

    /// The intensity brings the form forward: over 10 seeds, the same showings over loud music
    /// are more prominent than over quiet music.
    @Test func intensityBringsTheFormForward() {
        func prominence(_ intensity: Float) -> Float {
            (UInt32(1)...10).map { prominence(intensity, seed: $0) }.reduce(0, +) / 10
        }
        func prominence(_ intensity: Float, seed: UInt32) -> Float {
            var organic = ShapeOrganic(seed: seed)
            organic.draw(for: .helix)
            var frame = ShapeOrganic.Frame.legacy
            for _ in 0..<Int(10 * Self.fps) {
                frame = organic.advance(
                    ShapeOrganic.Moment(dt: 1 / Self.fps, intensity: intensity), formation: .helix)
            }
            return frame.a.x
        }
        #expect(prominence(1) > prominence(0) + 0.2)
    }
}
