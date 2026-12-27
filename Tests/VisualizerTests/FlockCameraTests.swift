import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Full 360° quaternion camera (ADR 0256): continuous pole-crossing basis, overhead and
/// underneath orb projection, and piano glint unprojection from any angle.
@Suite(.largeStack) struct FlockCameraTests {
    /// Looking straight down from the top pole (+π/2), straight up from underneath (-π/2), and
    /// inverted (+π) keeps positive, identical projected orb radii for an orb at the center.
    @Test func orbProjectionStaysPositiveOverheadAndUnderneath() {
        let equator = FlockRenderer.camera(
            azimuth: 0, elevation: 0, distance: 3, fieldOfView: 1, aspect: 1.5)
        let baseline = FlockRenderer.place(
            of: SIMD4(0, 0, 0, 0.2), equator, width: 192, height: 128)
        #expect(baseline.z > 1)
        for elevation: Float in [.pi / 2, -.pi / 2, .pi, -.pi, 2.1] {
            let vp = FlockRenderer.camera(
                azimuth: 1.1, elevation: elevation, distance: 3, fieldOfView: 1, aspect: 1.5)
            let place = FlockRenderer.place(of: SIMD4(0, 0, 0, 0.2), vp, width: 192, height: 128)
            #expect(abs(place.x - 96) < 1e-3 && abs(place.y - 64) < 1e-3)
            #expect(
                abs(place.z - baseline.z) < 1e-3,
                "radius \(place.z) vs \(baseline.z) at elevation \(elevation)")
        }
    }

    /// Piano glints unproject to the requested screen position from straight overhead and
    /// underneath as well as at the equator.
    @Test func pianoGlintsLandOnTargetOverheadAndUnderneath() {
        var glints = SIMD16<Float>.zero
        glints[0] = -0.5
        glints[1] = 0.4
        glints[2] = 1
        for elevation: Float in [.pi / 2, -.pi / 2, .pi] {
            let vp = FlockRenderer.camera(
                azimuth: 0.9, elevation: elevation, distance: 2.5, fieldOfView: 1.1,
                aspect: 16.0 / 9)
            let note = FlockRenderer.notes(glints, viewProjection: vp).0
            let clip = vp * SIMD4(note.x, note.y, note.z, 1)
            #expect(abs(clip.x / clip.w + 0.5) < 1e-3 && abs(clip.y / clip.w - 0.4) < 1e-3)
        }
    }

    /// The form's body reaches the frame: the aim shifts the picture, the nearness brings the
    /// camera floor in to its fill on calm music, the softness goes to the bound,
    /// and the way the camera looks, which the shading and the glints read, is the camera's
    /// own, not the shifted frame's.
    @Test func theBodyReachesTheFrame() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1_000)
        renderer.tuning[.director] = 0
        renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .rings)!)
        var calm = Ambience.Frame()
        calm.calm = 0.5
        renderer.ambience = calm
        renderer.cameraFloor.follow(1.2, dt: 0)
        let aim = SIMD2<Float>(0.3, -0.15)
        renderer.body = FormBody.Follow(
            shown: FormBody.Frame(aim: aim, nearer: 1, softness: 0.8, hardness: 0.2))
        let u = renderer.makeUniforms(
            LiveFeatures.untapped, dt: 1.0 / 60, headroom: 1, width: 160, height: 90)
        let center = u.viewProjection * SIMD4<Float>(0, 0, 0, 1)
        let shifted = SIMD2(center.x, center.y) / center.w
        #expect(simd_length(shifted - aim) < 0.005, "the center at \(shifted)")
        #expect(abs(u.body.x - FormBody.softness(0.8, calm: 0.5)) < 0.01, "softness \(u.body.x)")
        // Half calm, the camera stands where the floor frames a reach of 1.2 at 1.45 of the
        // half height for the nearness, more for the edge's hardness.
        let fieldOfView = renderer.tuning.float(.fieldOfView)
        let fill = 1.45 + (CameraFloor.notCalmFill - CameraFloor.fill) * 0.5 * 0.2
        let near = CameraFloor.least(reach: 1.2, fieldOfView: fieldOfView, fill: fill)
        let whole = CameraFloor.least(reach: 1.2, fieldOfView: fieldOfView)
        #expect(abs(center.w - near) < 0.01 * near, "at \(center.w), \(near) near, \(whole) whole")
        let own = FlockRenderer.aimed(u.viewProjection, at: -SIMD2(u.body.y, u.body.z))
        let way = SIMD3(u.noteShape.x, u.noteShape.y, u.noteShape.z)
        #expect(simd_dot(way, FlockRenderer.lookWay(own)) > 0.99999)
        // The shifted frame's way is off by more than a degree here.
        #expect(simd_dot(FlockRenderer.lookWay(u.viewProjection), way) < cos(Float.pi / 180))
        // On music that isn't calm a hard edge is framed nearer, whatever the nearness.
        renderer.ambience = Ambience.Frame()
        renderer.body = FormBody.Follow(shown: FormBody.Frame(nearer: 0, softness: 0, hardness: 1))
        let hard = renderer.makeUniforms(
            LiveFeatures.untapped, dt: 1.0 / 60, headroom: 1, width: 160, height: 90)
        let hardAt = (hard.viewProjection * SIMD4<Float>(0, 0, 0, 1)).w
        let nearest = CameraFloor.least(
            reach: 1.2, fieldOfView: fieldOfView, fill: CameraFloor.notCalmFill)
        #expect(abs(hardAt - nearest) < 0.01 * nearest, "at \(hardAt), \(nearest) near")
    }

    /// The place's lead reaches the frame (99u2): with the piano leading the place, a high
    /// note's aim sits higher and to the right of a low note's in the uniforms the shader
    /// reads, through the director's pull, the ambience's give, the renderer's spring and the
    /// share the camera stands outside the flock. Fails without the aim's mix in
    /// `driveShapes`.
    @Test func thePlacesLeadReachesTheFrame() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1_000)
        var u = renderer.makeUniforms(
            LiveFeatures.untapped, dt: 1.0 / 30, headroom: 1, width: 160, height: 90)
        /// The aim after `seconds` more of the piano on `key`.
        func play(_ key: Float, from: Int, seconds: Int) -> SIMD2<Float> {
            for index in from..<(from + seconds * 30) {
                var features = DirectorTests.ambient(Double(index) / 30)
                features.piano = 0.9
                features.notes = SIMD8(key, 0.8, 0, 0, 0, 0, 0, 0)
                u = renderer.makeUniforms(
                    features, dt: 1.0 / 30, headroom: 1, width: 160, height: 90)
            }
            return SIMD2(u.body.y, u.body.z)
        }
        // The low note first, then the high one, so the track's notes span both.
        _ = play(40, from: 0, seconds: 8)
        let high = play(90, from: 8 * 30, seconds: 8)
        #expect(renderer.director.leadVoice.lead(of: .place) == .piano)
        let low = play(40, from: 16 * 30, seconds: 8)
        #expect(high.x - low.x > 0.2 && high.y - low.y > 0.1, "high \(high), low \(low)")
    }

    /// The riff's hue reaches the tone pass (99v-c): over a four-beat figure at 150 BPM with
    /// the melody under its floor, the riff leads the hue, and the hue the renderer reads, its
    /// swing taken off, is the hue of the key the riff holds (`RiffSteps`), not the melody's
    /// note now. Fails if the riff gives the melody's hue (`case .riff: melodyHue` in
    /// `Director.leadHue`).
    @Test func theRiffsHueReachesTheRenderer() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1_000)
        // Answer Budget slows the hue in calm music before a peak (`QuietBuild`), as this reads.
        renderer.tuning[.answerBudget] = 0
        let figure: [Float] = [60, 62, 64, 65, 67, 69, 71, 72]
        let fps = 30.0
        var u = renderer.makeUniforms(
            LiveFeatures.untapped, dt: Float(1 / fps), headroom: 1, width: 160, height: 90)
        for index in 1...Int(40 * fps) {
            let seconds = Double(index) / fps
            let since = seconds.truncatingRemainder(dividingBy: 0.4)
            let kick = Float(exp(-since / 0.15))
            var bands = SIMD16<Float>(repeating: 0.5)
            for band in 0..<5 { bands[band] = 0.6 + 0.3 * kick }
            var features = LiveFeatures(
                bands: bands, level: 0.8, onsets: SIMD3(kick, 0, 0), isTapped: true)
            let key = figure[Int(seconds / 0.2) % figure.count]
            features.melody = MelodyReading(key: key, confidence: 0.4)
            features.pitchClasses[Int(key) % 12] = 0.5
            if since < 1 / fps {
                features.drums = DrumReading(
                    kick: 0.8, snare: 0, hat: 0, kickConfidence: 0.4, snareConfidence: 0,
                    hatConfidence: 0)
            }
            u = renderer.makeUniforms(
                features, dt: Float(1 / fps), headroom: 1, width: 160, height: 90)
        }
        let direction = try #require(renderer.direction)
        let director = renderer.director
        #expect(director.leadVoice.lead(of: .hue) == .riff, "\(director.leadVoice.line)")
        let riffHue = PitchMap.hue(ofKey: try #require(director.riffSteps.key))
        let swing = direction.hueBand * direction.hueFree * sin(2 * .pi * renderer.huePhase)
        let shown = KeyHue.wrapped(u.stir.z - swing - riffHue)
        #expect(abs(shown) < 0.02, "the tone pass's hue is \(shown) off the riff's")
        let note = PitchMap.hue(ofClass: try #require(director.melody.note))
        #expect(abs(KeyHue.wrapped(note - riffHue)) > 0.05, "the melody's note is the riff's")
    }

    /// The hue's lead holds the renderer's swing (99u2): with a melody leading the hue, the
    /// hue the tone pass reads swings around the base hue by the band times the hue's free
    /// share, nearly 0, not by the whole band. Fails if the band reaches the renderer unscaled
    /// (`hueBand * hueFree` made `hueBand` in `Direction.value(of:)`).
    @Test func theHuesLeadHoldsTheSwing() throws {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1_000)
        var u = renderer.makeUniforms(
            LiveFeatures.untapped, dt: 1.0 / 30, headroom: 1, width: 160, height: 90)
        for index in 1...(8 * 30) {
            var features = DirectorTests.hard(Double(index) / 30)
            features.melody = MelodyReading(key: 64, confidence: 0.9)
            // The last frame at the top of the swing's wave, where the whole band shows.
            if index == 8 * 30 { renderer.huePhase = 0.25 }
            u = renderer.makeUniforms(features, dt: 1.0 / 30, headroom: 1, width: 160, height: 90)
        }
        let direction = try #require(renderer.direction)
        #expect(renderer.director.leadVoice.lead(of: .hue) == .melody)
        #expect(direction.hueFree < 0.1, "free \(direction.hueFree)")
        let wave = sin(2 * .pi * renderer.huePhase)
        let swung = direction.baseHue + direction.hueBand * direction.hueFree * wave
        let whole = direction.baseHue + direction.hueBand * wave
        #expect(abs(u.stir.z - swung) < 1e-5, "\(u.stir.z) against \(swung)")
        // The band the director paces in at a track's start is small, but far over the
        // uniform's tolerance.
        #expect(abs(whole - swung) > 1e-3, "the whole band's swing \(whole) is \(swung)'s")
    }

    /// A view from inside the flock, which the drift's aim doesn't move, turns to a lead's
    /// aim by `FormBody.insideLook` of it, and not at all with no lead. Fails without the
    /// lead's share (`shownBody.held * FormBody.insideLook` dropped in `makeUniforms`).
    @Test func aViewFromInsideTurnsToTheLeadsAim() throws {
        func center(held: Float) throws -> SIMD2<Float> {
            let renderer = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 1_000)
            renderer.tuning[.director] = 0
            renderer.tuning[.formation] = Double(Formation.allCases.firstIndex(of: .tunnel)!)
            renderer.body = FormBody.Follow(
                shown: FormBody.Frame(aim: SIMD2(0.3, 0.15), held: held))
            let u = renderer.makeUniforms(
                LiveFeatures.untapped, dt: 0, headroom: 1, width: 160, height: 90)
            return SIMD2(u.body.y, u.body.z)
        }
        #expect(simd_length(try center(held: 0)) < 1e-4)
        let led = try center(held: 1)
        #expect(simd_length(led - FormBody.insideLook * SIMD2(0.3, 0.15)) < 0.01, "\(led)")
    }

    /// A snapshot's pose, read from a written `snapshot.json`, reaches the frame when a corpus
    /// render holds the camera at it (ADR 0408): the frame's matrix is the one the snapshot
    /// recorded, shifted by its aim, at the snapshot's aspect; the light reads its distances;
    /// the first frame held cuts and the next doesn't. Mutations: the renderer ignoring
    /// `pinnedPose` fails; the pose's orientation read in another order fails.
    @Test func aSnapshotsPoseReachesTheFrame() throws {
        let json = CorpusPaths.fixtures.appendingPathComponent(
            "snapshot/snapshot.json", isDirectory: false)
        let snapshot = try VisualizerSnapshot.decoded(Data(contentsOf: json))
        let recorded = try SnapshotMoment.Pose.read(snapshot.frame.camera)
        // The owner's frame was 1728 by 1056.
        let (width, height) = (108, 66)
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 1_000)
        renderer.tuning[.director] = 0
        _ = renderer.makeUniforms(
            LiveFeatures.untapped, dt: 1.0 / 120, headroom: 1, width: width, height: height)
        renderer.pinnedPose = SnapshotRender.pinned(
            recorded, aspect: Float(width) / Float(height))
        let u = renderer.makeUniforms(
            LiveFeatures.untapped, dt: 1.0 / 120, headroom: 1, width: width, height: height)
        let pose = try #require(renderer.pose)
        #expect(pose.cut)
        #expect(pose.camera.distance == recorded.distance && pose.outside == recorded.outside)
        let drawn = FlockRenderer.aimed(recorded.viewProjection, at: recorded.aim)
        for column in 0..<4 {
            let off = simd_length(u.viewProjection[column] - drawn[column])
            #expect(off < 1e-4, "column \(column) off by \(off)")
        }
        #expect(
            pose.framedDistance == recorded.framedDistance && pose.depth == recorded.depth)
        _ = renderer.makeUniforms(
            LiveFeatures.untapped, dt: 1.0 / 120, headroom: 1, width: width, height: height)
        #expect(renderer.pose?.cut == false)
    }

    /// A small flock with the director off and the panel's `spread`, stepped `frames` frames
    /// at 60 fps with its body held at `body`, and its particles' positions and numbers.
    static func flock(
        _ body: FormBody.Frame, spread: Double, frames: Int = 90
    ) throws -> [SIMD4<Float>] {
        let renderer = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4_096)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.spread] = spread
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<frames {
            renderer.body = FormBody.Follow(shown: body)
            renderer.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        return try renderer.readPositions()
    }

    /// A showing split in two: each particle keeps to its own part, by its own number, through
    /// the renderer's gate at half the panel's spread; a field spread to fill the sphere and a
    /// drop's compression keep one bound.
    @Test func eachParticleKeepsToItsPart() throws {
        var split = FormBody.Frame()
        (split.apart, split.parts) = (1, 2)
        let apart = FormBody.partsApart * FlockRenderer.sphereRadius
        func means(spread: Double) throws -> [Float] {
            var sums = [Float](repeating: 0, count: 2)
            var counts = [Float](repeating: 0, count: 2)
            for point in try Self.flock(split, spread: spread) {
                let part = min(Int((point.w * 3571).truncatingRemainder(dividingBy: 1) * 2), 1)
                sums[part] += point.x
                counts[part] += 1
            }
            return zip(sums, counts).map { $0 / max($1, 1) }
        }
        let half = try means(spread: 0.5)
        #expect(half[0] > 0.15 * apart && half[1] < -0.15 * apart, "means \(half), \(apart)")
        let full = try means(spread: 1)
        #expect(abs(full[0] - full[1]) < 0.1 * apart, "means \(full), \(apart)")
        let compressed = FlockRenderer.partsApart(
            1, outside: 1, cells: 0, spread: 0.5, compression: 1)
        #expect(compressed == 0)
    }

    /// Hard music with the director on, from 8 s, once the first showing's band has eased in,
    /// as the ribbons it opens on throw the flock out: with Edge Band 0 a quarter of it piles
    /// on the grid's guard, the shell that draws the hard-edged disc, and with the band nearly
    /// none reaches it (ADR 0346). Measured 0.26 and 0.001;
    /// with the band's uniform left at 0 (`uniforms.body.w`), 0.26 and 0.26, and it fails.
    @Test func theBoundsBandKeepsTheFlockOffTheGuard() throws {
        func piled(band: Double) throws -> Float {
            let made = try FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 20_000)
            made.tuning[.edgeBand] = band
            // The band alone at the guard: the outline and Flock Order held at 0 (ADR 0483).
            made.tuning[.boundOutline] = 0
            made.tuning.holdFlockLevers()
            // Slow Body slows hard music's flock (plan item 29), so too little of it reaches
            // the guard with the wall for the band to be measured against.
            made.tuning[.slowBody] = 0
            // A strand that escapes skips the band and the guard on purpose (ADR 0490).
            made.tuning[.escapeStrands] = 0
            // What lives in the larger world is past the edge on purpose (ADR 0573).
            made.tuning[.largerWorld] = 0
            // The flocks that part from the body have no such edge, and go by it (ADR 0629).
            made.tuning[.manyFlocks] = 0
            // The areas' answers hold the body together at its edge (ADR 0640).
            made.tuning[.listeningAreas] = 0
            var shaping = AudioShaping()
            var most: Float = 0
            for batch in 0..<28 {
                try autoreleasepool {
                    let commands = try #require(made.makeCommandBuffer())
                    for step in 0..<30 {
                        let features = shaping.features(
                            live: DirectorTests.hard(Double(batch * 30 + step) / 60), mode: .live,
                            smoothingSeconds: made.tuning[.audioSmoothing], dt: 1.0 / 60)
                        made.encodeStep(features: features, dt: 1.0 / 60, on: commands)
                    }
                    commands.commit()
                    commands.waitUntilCompleted()
                    guard batch >= 16, batch % 2 == 0 else { return }
                    most = max(most, try CorpusPrevalence.guardShare(made))
                }
            }
            return most
        }
        let wall = try piled(band: 0)
        let band = try piled(band: 1)
        #expect(wall > 0.1, "with the wall \(wall) at the guard")
        #expect(band < 0.04, "with the band \(band) at the guard")
    }

    /// The form's aim (`FormBody`) moves every point of the picture by the same share of the
    /// frame, near or far, so no part moves apart from the rest, and keeps its size.
    @Test func theAimShiftsThePictureAsOne() {
        let vp = FlockRenderer.camera(
            azimuth: 0.7, elevation: 0.2, distance: 2.4, fieldOfView: 1.2, aspect: 16.0 / 9)
        let aim = SIMD2<Float>(0.3, -0.15)
        let aimed = FlockRenderer.aimed(vp, at: aim)
        for point in [SIMD3<Float>(0, 0, 0), SIMD3(0.8, -0.3, 0.5), SIMD3(-0.6, 0.4, -0.9)] {
            let before = vp * SIMD4(point, 1)
            let after = aimed * SIMD4(point, 1)
            let moved = SIMD2(after.x, after.y) / after.w - SIMD2(before.x, before.y) / before.w
            #expect(simd_length(moved - aim) < 1e-5, "\(point) moved \(moved)")
            #expect(abs(after.w - before.w) < 1e-6 && abs(after.z - before.z) < 1e-6)
        }
    }
}
