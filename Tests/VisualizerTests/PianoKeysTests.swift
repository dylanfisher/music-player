import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// A piano's struck notes as glints (ADR 0253).
@Suite(.largeStack) struct PianoKeysTests {
    /// Two notes, a low one soft and a high one hard, at a piano confidence of `piano`.
    static func heard(piano: Float) -> LiveFeatures {
        LiveFeatures(
            bands: .zero, level: 0.5, onsets: .zero, isTapped: true,
            notes: SIMD8(84, 1, 40, 0.5, 0, 0, 0, 0), piano: piano)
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

    /// Once the track reads as piano-like, a struck note lights the flock where it landed on
    /// the frame (its key's place, moved by its drawn place, ADR 0450), many times what the
    /// same frame holds there with Piano Notes at 0, and leaves the rest of the frame as it
    /// was. Four keys' light summed: one key's place holds a few particles, whose light at a
    /// single key ran from 1.7 to 2.5 times with where they happened to fly.
    @Test func aStruckNoteLightsTheFlockAtItsPlace() throws {
        let (width, height) = (320, 180)
        // Where the note landed on the frame: its key's place, moved by its drawn place at the
        // default Piano Answers (ADR 0450), and by the camera's aim, which shifts the whole
        // picture, the glints with it (`FlockRenderer.aimed`).
        var landed: SIMD2<Float>?
        func frame(key: Float, amount: Double) throws -> [Float] {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 300_000)
            renderer.tuning.silenceSwarm()
            // The note alone: what else moves the flock parts the two runs far from it too.
            renderer.tuning.holdNewLevers()
            renderer.tuning[.pianoNotes] = amount
            // Over 0 the note's light is a chain at its rift, not at its place (ADR 0460).
            renderer.tuning[.flashTravel] = 0
            renderer.tuning[.spread] = 1
            // Seed 1's look has swimmers; coupled, they gather into the field and change who
            // lies at the key's place (ADR 0440). `SwimmersFeelTests` lights them.
            renderer.tuning[.swimmersFeel] = 0
            // The whole track's traits, which the brightness was measured on (ADR 0461).
            renderer.tuning[.partShare] = 0
            // What the flock does over the whole frame as the music settles or stops is not a key's.
            for lever: Tune in [.quietRest, .catchRelease, .momentum, .largerWorld] {
                renderer.tuning[lever] = 0
            }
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
                    if amount > 0, let direction = renderer.direction {
                        let placed = direction.pianoLanes.placed(direction.glints)
                        let aim = try #require(renderer.pose).aim
                        landed = SIMD2(placed[0], placed[1]) + aim
                    }
                } else {
                    renderer.encodeStep(features: features, dt: 1.0 / 60, on: commands)
                }
            }
            commands.commit()
            commands.waitUntilCompleted()
            return try renderer.pixels(of: target)
        }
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
        var (lit, unlit): (Float, Float) = (0, 0)
        for key: Float in [60, 70, 81, 90] {
            let on = try frame(key: key, amount: 1)
            let off = try frame(key: key, amount: 0)
            let place = try #require(landed)
            let at = (
                x: Int((place.x + 1) / 2 * Float(width)),
                y: Int((1 - place.y) / 2 * Float(height))
            )
            lit += light(on, x: at.x, y: at.y)
            unlit += light(off, x: at.x, y: at.y)
            // A place across the frame from it: a drawn place may sit near the middle, where
            // the mirrored place would be beside it.
            let away = (
                x: Int(((place.x > 0 ? -0.6 : 0.6) + 1) / 2 * Float(width)),
                y: Int((1 - (place.y > 0 ? -0.6 : 0.6)) / 2 * Float(height))
            )
            // Against the light the note adds at its place: the spot across is nearly dark, so one
            // particle passing there doubles it.
            let far = light(on, x: away.x, y: away.y) - light(off, x: away.x, y: away.y)
            let near = light(on, x: at.x, y: at.y) - light(off, x: at.x, y: at.y)
            #expect(
                abs(far) < 0.15 * near,
                "key \(key): \(far) more light at the opposite place, \(near) at the note's")
        }
        let there = lit / max(unlit, 1e-6)
        #expect(there > 1.5, "the notes' places are \(there) times as bright")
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
