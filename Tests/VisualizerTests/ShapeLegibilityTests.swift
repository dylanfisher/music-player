import Foundation
import Metal
import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Rule 16 on the GPU (99u's Legibility, ADR 0260): each shape as the viewer sees it, from its
/// framing camera, against the silhouette its formula draws. These measure what the shape test
/// can't: that a frame shows the outline, its holes dark, a cue for depth, and a crossfade that
/// reads as one shape or the other rather than a blob.
@Suite(.serialized, .largeStack) struct ShapeLegibilityTests {
    static let width = 320
    static let height = 180
    /// A pixel this bright or brighter counts as lit.
    static let lit: Float = 0.05
    /// `VISUALIZER_LEGIBILITY_STILLS` names a folder each measured frame is written to, its
    /// silhouette's pixels tinted red and its holes blue, to look at.
    static let stills = ProcessInfo.processInfo.environment["VISUALIZER_LEGIBILITY_STILLS"].map {
        URL(fileURLWithPath: $0)
    }

    /// What one frame shows of a shape.
    struct Seen: CustomStringConvertible {
        /// The share of the frame's light inside the shape's silhouette.
        var inside: Float
        /// The share of the on-shape particles' own light inside it.
        var placed: Float
        /// The share of the silhouette's pixels that are lit.
        var filled: Float
        /// The on-shape particles' light per pixel in the silhouette's holes against per pixel
        /// on it; nil for a view with no holes.
        var holes: Float?
        /// The on-shape particles' mean light on the half nearer the camera than the shape's
        /// center against the farther half; nil with no light on the farther half, which can't
        /// be measured, and so doesn't pass.
        var depth: Float?
        /// The share of the frame near white, and the stops the ceiling took the picture down.
        var white: Float
        var stops: Float
        /// How far off the shape's axis the camera looked, in degrees.
        var offAxis: Float

        var description: String {
            String(
                format:
                    "inside %.2f placed %.2f filled %.2f holes %@ depth %@ white %.3f stops %.2f"
                    + " at %.0f°",
                inside, placed, filled, holes.map { String(format: "%.2f", $0) } ?? "-",
                depth.map { String(format: "%.2f", $0) } ?? "-", white, stops, offAxis)
        }
    }

    /// A renderer with the director off, no swarm, the camera's orbit stopped 20° above the
    /// plane square to the shapes' axis, where its framing can turn it, and `formation` fixed,
    /// drawn `frames` frames into a target as the app draws them. The organic treatment is off
    /// unless `organic`: the outline measures here guard the shapes' places and light under it,
    /// which the treatment loosens on purpose, and `OrganicShapeTests` checks what it changes
    /// (ADR 0276).
    static func shown(
        _ formation: Formation, particles: Int = FlockLookTests.particles, frames: Int = 600,
        width: Int = width, height: Int = height, organic: Bool = false,
        configure: (FlockRenderer) -> Void = { _ in }
    ) throws -> (renderer: FlockRenderer, target: MTLTexture) {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: particles)
        made.restingShapes.organic.isOn = organic
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        made.tuning[.cameraOrbit] = 0
        made.cameraElevation = 0.35
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        configure(made)
        let target = try made.makeTarget(width: width, height: height)
        for _ in 0..<frames {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                made.encodeFrame(
                    into: target, features: .untapped, dt: 1.0 / 60, headroom: 1, on: commands)
                commands.commit()
                commands.waitUntilCompleted()
            }
        }
        return (made, target)
    }

    /// Where `point` lands in a `width` by `height` frame, rows from the top; nil behind the
    /// camera or off the frame.
    static func pixel(
        _ point: SIMD3<Float>, _ viewProjection: simd_float4x4, width: Int, height: Int
    ) -> Int? {
        let clip = viewProjection * SIMD4(point, 1)
        guard clip.w > 1e-4 else { return nil }
        let x = Int(((clip.x / clip.w) * 0.5 + 0.5) * Float(width))
        let y = Int((0.5 - (clip.y / clip.w) * 0.5) * Float(height))
        guard x >= 0, x < width, y >= 0, y < height else { return nil }
        return y * width + x
    }

    /// The frame of the formations' axis, as the shader builds it.
    static func frame(_ step: FlockUniforms) -> (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>) {
        let a = SIMD3(step.axis.x, step.axis.y, step.axis.z)
        let b = simd_normalize(simd_cross(a, abs(a.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)))
        return (a, b, simd_cross(a, b))
    }

    /// Particle `id`'s place on `kind` in world space, the tunnel's from where it is.
    static func place(
        _ kind: ShapeKind, variant: Float, id: Int, at position: SIMD4<Float>,
        step: FlockUniforms
    ) -> SIMD3<Float> {
        let (a, b, c) = frame(step)
        let point = SIMD3(position.x, position.y, position.z)
        let local = SIMD3(simd_dot(point, a), simd_dot(point, b), simd_dot(point, c))
        if kind.rawValue >= ShapeKind.cymatics.rawValue {
            let wanted =
                FlockMusicShapeTests.place(kind, variant: variant, id: UInt32(id), step: step)
                ?? local
            return wanted.x * a + wanted.y * b + wanted.z * c
        }
        let wanted = FlockShapeTests.target(
            kind, variant: variant, id: UInt32(id), local: local, r: step.shapeWeights.z,
            params: step.shapeParams, spacing: step.fold.w)
        return wanted.x * a + wanted.y * b + wanted.z * c
    }

    /// A mask of the pixels `points` fall in, grown by `grow` pixels each way.
    static func mask(
        _ points: [SIMD3<Float>], _ viewProjection: simd_float4x4, grow: Int, width: Int,
        height: Int
    ) -> [Bool] {
        var hit = [Bool](repeating: false, count: width * height)
        for point in points {
            if let index = pixel(point, viewProjection, width: width, height: height) {
                hit[index] = true
            }
        }
        guard grow > 0 else { return hit }
        var grown = hit
        for y in 0..<height {
            for x in 0..<width where hit[y * width + x] {
                for dy in -grow...grow {
                    for dx in -grow...grow {
                        let (gx, gy) = (x + dx, y + dy)
                        if gx >= 0, gx < width, gy >= 0, gy < height {
                            grown[gy * width + gx] = true
                        }
                    }
                }
            }
        }
        return grown
    }

    /// The pixels off `shape`, by more than its growth, that lie between its pixels both across
    /// and down: the torus's center, the tunnel's bore, the gaps between a knot's strands.
    static func holes(of shape: [Bool], width: Int, height: Int) -> [Bool] {
        var rows = [(Int, Int)](repeating: (width, -1), count: height)
        var columns = [(Int, Int)](repeating: (height, -1), count: width)
        for y in 0..<height {
            for x in 0..<width where shape[y * width + x] {
                rows[y] = (min(rows[y].0, x), max(rows[y].1, x))
                columns[x] = (min(columns[x].0, y), max(columns[x].1, y))
            }
        }
        var inside = [Bool](repeating: false, count: width * height)
        for y in 0..<height {
            for x in 0..<width where !shape[y * width + x] {
                inside[y * width + x] =
                    x > rows[y].0 && x < rows[y].1 && y > columns[x].0 && y < columns[x].1
            }
        }
        return inside
    }

    /// What `target` shows of the shape `renderer` last stepped, or `stepped` with the
    /// uniforms a test changed, the first Shape Share of the particles, by identity, on it,
    /// measured against `silhouette` where its places don't draw it.
    static func measure(
        _ renderer: FlockRenderer, _ target: MTLTexture, name: String,
        silhouette: [SIMD3<Float>]? = nil, step stepped: FlockUniforms? = nil
    ) throws -> Seen {
        let step = try #require(stepped ?? renderer.lastStep)
        let (width, height) = (target.width, target.height)
        let kind = try #require(ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5)))
        let positions = try renderer.readPositions()
        let lights = try renderer.readLights()
        let frame = try renderer.pixels(of: target)
        let vp = step.viewProjection
        let held = step.shapeWeights.w * Float(positions.count)
        let ids = positions.indices.filter { Float($0) < held }
        let places =
            silhouette
            ?? ids.map {
                place(kind, variant: step.shapeKinds.y, id: $0, at: positions[$0], step: step)
            }
        let shape = mask(places, vp, grow: 1, width: width, height: height)
        let wide = mask(places, vp, grow: 3, width: width, height: height)
        let gaps = holes(of: wide, width: width, height: height)
        var (total, inside, shapePixels, filled) = (Float(0), Float(0), 0, 0)
        for index in 0..<(width * height) {
            let light = max(frame[4 * index], frame[4 * index + 1], frame[4 * index + 2])
            total += light
            if shape[index] {
                inside += light
                shapePixels += 1
                if light >= lit { filled += 1 }
            }
        }
        // The on-shape particles' own light, splatted on the CPU, for the holes and the depth.
        var splat = [Float](repeating: 0, count: width * height)
        let center = (vp * SIMD4(0, 0, 0, 1)).w
        var near = SIMD2<Float>.zero
        var far = SIMD2<Float>.zero
        for id in ids {
            let p = SIMD3(positions[id].x, positions[id].y, positions[id].z)
            let light = max(lights[id].x, lights[id].y, lights[id].z)
            if let index = pixel(p, vp, width: width, height: height) { splat[index] += light }
            if (vp * SIMD4(p, 1)).w < center {
                near += SIMD2(light, 1)
            } else {
                far += SIMD2(light, 1)
            }
        }
        var onShape = SIMD2<Float>.zero
        var inHoles = SIMD2<Float>.zero
        var splatted: Float = 0
        for index in 0..<(width * height) {
            splatted += splat[index]
            if shape[index] { onShape += SIMD2(splat[index], 1) }
            if gaps[index] { inHoles += SIMD2(splat[index], 1) }
        }
        if let stills {
            var tinted = frame
            for index in 0..<(width * height) {
                if shape[index] { tinted[4 * index] += 0.25 }
                if gaps[index] { tinted[4 * index + 2] += 0.25 }
            }
            try FileManager.default.createDirectory(at: stills, withIntermediateDirectories: true)
            try StillImage.writePNG(
                StillImage.image(tinted, width: width, height: height),
                to: stills.appendingPathComponent(name + ".png"))
        }
        let holes: Float? =
            inHoles.y >= 30 && onShape.x > 0
            ? (inHoles.x / inHoles.y) / (onShape.x / onShape.y) : nil
        let depth: Float? =
            far.x > 0 && near.y > 0 ? (near.x / near.y) / (far.x / far.y) : nil
        return Seen(
            inside: inside / max(total, 1e-6), placed: onShape.x / max(splatted, 1e-6),
            filled: Float(filled) / Float(max(shapePixels, 1)),
            holes: holes, depth: depth,
            white: FlockTrackTests.whiteShare(frame), stops: renderer.lightCeiling.stops,
            offAxis: acos(min(abs(renderer.cameraAlong), 1)) * 180 / .pi)
    }

    /// The shapes that don't yet read from their framing camera after the fixes of 99u's
    /// Legibility, the orchestrator's to cut or rework (ADR 0260): the Möbius strip, which
    /// places and fills its silhouette but whose halves light nearly alike, a strip too narrow
    /// to shade much near and far, and the tunnel, seen from inside, with no silhouette to
    /// measure and no far half lit.
    static let flat: Set<Formation> = [.mobius]
    static let unread: Set<Formation> = [.tunnel]

    /// Each shape from its framing camera at 65,536 particles: the light of the particles it
    /// holds lies on its silhouette, which they fill; its holes are dark; and its near half
    /// is lit well over its far half, for depth. A soak test: seven shapes of 600 drawn frames.
    @Test(.soak, arguments: FlockShapeTests.shapes)
    func eachShapeReadsFromItsFramingCamera(_ formation: Formation) throws {
        let (renderer, target) = try Self.shown(formation)
        let seen = try Self.measure(renderer, target, name: "seen-\(formation)")
        print("SEEN \(formation) \(seen)")
        let outline = {
            #expect(seen.placed > 0.85 && seen.filled > 0.9, "\(formation): \(seen)")
            #expect((seen.holes ?? 0) < 0.1, "\(formation): \(seen)")
        }
        let depth = { #expect((seen.depth ?? 0) > 1.6, "\(formation): \(seen)") }
        if Self.unread.contains(formation) {
            withKnownIssue("\(formation) doesn't read yet (ADR 0260)") {
                outline()
                depth()
            }
        } else if Self.flat.contains(formation) {
            outline()
            withKnownIssue("\(formation) has too little depth yet (ADR 0260)") { depth() }
        } else {
            outline()
            depth()
        }
    }

    /// The sphere from its framing camera, small and short enough for the normal pass: the
    /// light of the particles it holds lies on its silhouette, which they fill, its near half
    /// lit well over its far half, its far side turned from the light.
    @Test func theSphereReadsFromItsFramingCamera() throws {
        let (renderer, target) = try Self.shown(.sphere, particles: 16384, frames: 240)
        let seen = try Self.measure(renderer, target, name: "seen-sphere-small")
        #expect(seen.placed > 0.9 && seen.filled > 0.8, "\(seen)")
        #expect((seen.depth ?? 0) > 2.5, "\(seen)")
    }

    /// The share of the held particles' light that the frame shows nearer one of their places
    /// on `a` or `b` than the blob of the two places' mean, with `a` and `b` held at half
    /// weight each, as seen from `a`'s framing camera.
    static func crossfade(
        _ a: Formation, _ b: Formation, particles: Int = FlockLookTests.particles,
        frames: Int = 600
    ) throws -> Float {
        let pull = Float(Tune.formationPull.defaultValue)
        let (renderer, target) = try shown(a, particles: particles, frames: frames) {
            $0.steerUniforms = { u in
                u.shapeKinds = SIMD4(
                    Float(a.shapeKind.rawValue), a.defaultVariant, Float(b.shapeKind.rawValue),
                    b.defaultVariant)
                u.shapeWeights.x = 0.5 * pull
                u.shapeWeights.y = 0.5 * pull
            }
        }
        let step = try #require(renderer.lastStep)
        let positions = try renderer.readPositions()
        let lights = try renderer.readLights()
        let size = SIMD2(Float(target.width), Float(target.height))
        func seen(_ point: SIMD3<Float>) -> SIMD2<Float> {
            let clip = step.viewProjection * SIMD4(point, 1)
            return SIMD2(clip.x, clip.y) / max(clip.w, 1e-4) * 0.5 * size
        }
        var (total, shapes) = (Float(0), Float(0))
        for (id, position) in FlockShapeTests.held(positions, step).enumerated() {
            let first = place(
                a.shapeKind, variant: a.defaultVariant, id: id, at: position, step: step)
            let second = place(
                b.shapeKind, variant: b.defaultVariant, id: id, at: position, step: step)
            let here = seen(SIMD3(position.x, position.y, position.z))
            let nearest = min(
                simd_distance(here, seen(first)), simd_distance(here, seen(second)))
            let light = max(lights[id].x, lights[id].y, lights[id].z)
            total += light
            if nearest < simd_distance(here, seen(0.5 * (first + second))) { shapes += light }
        }
        return shapes / max(total, 1e-6)
    }

    /// Halfway through a crossfade from a helix to a torus, the share of the frame's light on
    /// one shape or the other rather than on the blob of the particles' mean places.
    @Test func aCrossfadeReadsAsOneShapeOrTheOther() throws {
        let shapes = try Self.crossfade(.helix, .torus)
        print(String(format: "CROSSFADE helix-torus on a shape %.3f", shapes))
        #expect(shapes > 0.6, "\(shapes) of the light nearer a shape than the blob")
    }

    /// Each shape at full weight and 2 million particles, at 1920 by 1080: the share of the
    /// frame near white and the exposure. A soak test.
    @Test(.soak, arguments: FlockShapeTests.shapes)
    func eachShapeAtTwoMillionStaysUnderTheCeiling(_ formation: Formation) throws {
        let (renderer, target) = try Self.shown(
            formation, particles: 2_000_000, frames: 480, width: 1920, height: 1080)
        let seen = try Self.measure(renderer, target, name: "white-\(formation)")
        print("WHITE \(formation) \(seen)")
        #expect(seen.white <= Float(Tune.whiteCeiling.defaultValue), "\(formation): \(seen)")
        #expect(seen.stops < 0.05, "\(formation): \(seen)")
    }
}

extension ShapeLegibilityTests {
    /// Particles that spin with a shape at `rate` radians a second: how far, in radii, those
    /// it holds sit from their places after 10 s.
    static func offShape(_ formation: Formation, spinning rate: Float) throws -> Float {
        var spin: Float = 0
        let renderer = try FlockShapeTests.live(formation) {
            $0.steerUniforms = { u in
                spin += rate / 60
                u.shapeParams.w = spin
            }
        }
        var step = try #require(renderer.lastStep)
        step.shapeParams.w = spin
        return FlockShapeTests.offShape(try renderer.readPositions(), step) / step.shapeWeights.z
    }

    /// A shape spinning at the fastest the loudest mids turn it, `ShapeDrive.fastestSpin`, still
    /// holds its particles within the shape test's 0.15 R, so its spin reads as a turning
    /// shape rather than smearing it; the Möbius strip keeps a quarter of the spin. A soak
    /// test: four shapes of 600 frames.
    @Test(.soak, arguments: [Formation.torusKnot, .galaxy, .torus, .mobius])
    func theFastestSpinStillHoldsTheShape(_ formation: Formation) throws {
        let fastest = ShapeDrive.fastestSpin * (formation == .mobius ? ShapeDrive.mobiusSpin : 1)
        let off = try Self.offShape(formation, spinning: fastest)
        print("SPIN \(formation) \(off) R at \(fastest) rad/s")
        #expect(off < 0.15, "\(formation): \(off) R at \(fastest) rad/s")
    }

    /// The particles a torus holds give up most of the swarm's jitter, which would shake them
    /// off their places: with the jitter at its default they sit within 0.1 R (0.07; 0.14 when
    /// they kept it whole, 0.05 with no jitter), and at a Shape Share of 1, where they keep
    /// their separation, too (0.09; 0.17 when the give went with the separation's ease).
    /// 16384 particles, 240 frames.
    @Test(arguments: [0.5, 1.0])
    func theJitterDoesntShakeAHeldShape(share: Double) throws {
        let renderer = try FlockShapeTests.live(.torus, frames: 240, particles: 16384) {
            $0.tuning[.swarmJitter] = TuningValues()[.swarmJitter]
            $0.tuning[.shapeShare] = share
        }
        let step = try #require(renderer.lastStep)
        let off = FlockShapeTests.offShape(try renderer.readPositions(), step) / step.shapeWeights.z
        #expect(off < 0.1, "\(off) R")
    }
}
