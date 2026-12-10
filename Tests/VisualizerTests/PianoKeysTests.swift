import Foundation
import Metal
import Testing
import simd

@testable import Analysis
@testable import Visualizer

/// A piano's struck notes as glints (ADR 0253).
@Suite struct PianoKeysTests {
    /// Two notes, a low one soft and a high one hard, at a piano confidence of `piano`.
    static func heard(piano: Float) -> LiveFeatures {
        LiveFeatures(
            bands: .zero, level: 0.5, onsets: .zero, isTapped: true,
            notes: SIMD8(84, 1, 40, 0.5, 0, 0, 0, 0), piano: piano)
    }

    /// The glints come in only once the track has sounded piano-like for a while, and go once
    /// it hasn't; a low key glints left of a high one, a hard note brighter; 0 turns them off.
    @Test func glintsComeInWhileThePianoHoldsAndSitByPitch() {
        var keys = PianoKeys()
        let dt: Float = 1.0 / 60
        func run(_ seconds: Float, piano: Float, amount: Float = 1) -> SIMD16<Float> {
            var glints = SIMD16<Float>.zero
            for _ in 0..<Int(seconds / dt) {
                glints = keys.step(Self.heard(piano: piano), dt: dt, amount: amount)
            }
            return glints
        }
        #expect(run(PianoKeys.enterSeconds * 0.9, piano: 0.9)[2] == 0, "in before it held")
        let glints = run(PianoKeys.enterSeconds + 4 * PianoKeys.fadeSeconds, piano: 0.9)
        #expect(glints[2] > 0.9, "the hard note's light \(glints[2])")
        #expect(glints[6] > 0 && glints[6] < 0.5 * glints[2], "the soft note's light \(glints[6])")
        #expect(glints[4] < 0 && glints[0] > 0, "low at \(glints[4]), high at \(glints[0])")
        #expect(run(PianoKeys.leaveSeconds + 6 * PianoKeys.fadeSeconds, piano: 0.1)[2] < 0.01)
        var off = PianoKeys()
        for _ in 0..<600 {
            #expect(off.step(Self.heard(piano: 0.9), dt: dt, amount: 0) == .zero)
        }
    }

    /// A glint's place in the world falls on the frame where the glint says, wherever the
    /// camera looks from.
    @Test func aGlintLandsAtItsPlaceOnTheFrame() {
        var glints = SIMD16<Float>.zero
        glints[0] = -0.6
        glints[1] = 0.3
        glints[2] = 1
        for angle: Float in [0, 1.3, 4] {
            let viewProjection = FlockRenderer.camera(
                angle: angle, distance: 2, fieldOfView: 1.2, aspect: 16.0 / 9, above: 0.2)
            let note = FlockRenderer.notes(glints, viewProjection: viewProjection).0
            let clip = viewProjection * SIMD4(note.x, note.y, note.z, 1)
            #expect(abs(clip.x / clip.w + 0.6) < 1e-3 && abs(clip.y / clip.w - 0.3) < 1e-3)
            #expect(note.w == FlockRenderer.noteLight)
        }
    }

    /// Once the track reads as piano-like, a struck note lights the flock at its key's place on
    /// the frame, many times what the same frame holds there with Piano Notes at 0, and leaves
    /// the rest of the frame as it was.
    @Test func aStruckNoteLightsTheFlockAtItsPlace() throws {
        let (width, height) = (320, 180)
        let key: Float = 81
        func frame(amount: Double) throws -> [Float] {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 300_000)
            renderer.tuning.silenceSwarm()
            renderer.tuning[.pianoNotes] = amount
            renderer.tuning[.spread] = 1
            // A field fills the frame, so the key's place has particles to light whatever
            // look the seed would pick.
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .field)!)
            renderer.follow(
                track: VisualizedTrack(title: "piano", artist: nil, genre: nil), seed: 1)
            let target = try renderer.makeTarget(width: width, height: height)
            let commands = try #require(renderer.makeCommandBuffer())
            let steps = 4 * 60
            for step in 0..<steps {
                var features = Self.heard(piano: 0.9)
                // The note is struck for the last 0.2 s.
                features.notes = step >= steps - 12 ? SIMD8(key, 1, 0, 0, 0, 0, 0, 0) : .zero
                if step == steps - 1 {
                    renderer.encodeFrame(
                        into: target, features: features, dt: 1.0 / 60, headroom: 1,
                        on: commands)
                } else {
                    renderer.encodeStep(features: features, dt: 1.0 / 60, on: commands)
                }
            }
            commands.commit()
            commands.waitUntilCompleted()
            return try renderer.pixels(of: target)
        }
        let on = try frame(amount: 1)
        let off = try frame(amount: 0)
        let place = PianoKeys.place(of: key)
        let at = (
            x: Int((place.x + 1) / 2 * Float(width)), y: Int((1 - place.y) / 2 * Float(height))
        )
        func light(_ pixels: [Float], x: Int, y: Int) -> Float {
            var sum: Float = 0
            for row in (y - 6)...(y + 6) {
                for column in (x - 6)...(x + 6) {
                    let index = 4 * (row * width + column)
                    sum += pixels[index] + pixels[index + 1] + pixels[index + 2]
                }
            }
            return sum
        }
        let there = light(on, x: at.x, y: at.y) / max(light(off, x: at.x, y: at.y), 1e-6)
        let far =
            light(on, x: width - at.x, y: height - at.y)
            / max(light(off, x: width - at.x, y: height - at.y), 1e-6)
        #expect(there > 2, "the note's place is \(there) times as bright")
        #expect(abs(far - 1) < 0.2, "the opposite place is \(far) times as bright")
    }

    @Test func loudAndSoloPianoPassagesLiftGlintsAndEaseBack() {
        var keys = PianoKeys()
        let dt: Float = 1.0 / 60
        let solo = LiveFeatures(
            bands: .zero, level: 0.35, onsets: SIMD3(0.05, 0, 0), isTapped: true,
            notes: SIMD8(60, 1, 0, 0, 0, 0, 0, 0), piano: 0.9)
        let quietBusy = LiveFeatures(
            bands: .zero, level: 0.25, onsets: SIMD3(0.8, 0.4, 0.2), isTapped: true,
            notes: SIMD8(60, 1, 0, 0, 0, 0, 0, 0), piano: 0.55)
        var glints = SIMD16<Float>.zero
        for _ in 0..<240 { glints = keys.step(solo, dt: dt, amount: 1) }
        let lifted = glints[2] * FlockRenderer.noteLight
        #expect(lifted > 28, "lifted note brightness \(lifted) should exceed old peak 16")
        for _ in 0..<300 { glints = keys.step(quietBusy, dt: dt, amount: 1) }
        let easedBack = glints[2] * FlockRenderer.noteLight
        #expect(easedBack < lifted * 0.75, "eased back \(easedBack) from \(lifted)")
    }
}
