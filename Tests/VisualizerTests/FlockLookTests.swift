import Analysis
import Metal
import TestSupport
import Testing
import simd

@testable import Choreography
@testable import Visualizer

/// The looks on the GPU (ADR 0248): the formations' forces take the flock to their shapes, the
/// palettes color it differently, and the brightness laws spread its light.
@Suite(.serialized, .largeStack) struct FlockLookTests {
    static let particles = 65536

    /// A renderer with the director off and `formation`, `palette` and `law` fixed in the
    /// panel, stepped `frames` frames with no audio; the organic treatment off unless
    /// `organic`, since these measure the formations' own pull (ADR 0276).
    static func run(
        _ formation: Formation = .ribbons, palette: Palette = .hues,
        law: BrightnessLaw = .bright, frames: Int = 600, organic: Bool = false
    ) throws -> FlockRenderer {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: particles)
        made.restingShapes.organic.isOn = organic
        made.tuning[.director] = 0
        made.tuning.silenceSwarm()
        made.tuning[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        made.tuning[.palette] = Double(Palette.allCases.firstIndex(of: palette)!)
        made.tuning[.brightnessLaw] = Double(BrightnessLaw.allCases.firstIndex(of: law)!)
        let commands = try #require(made.makeCommandBuffer())
        for _ in 0..<frames {
            made.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil, "\(String(describing: commands.error))")
        return made
    }

    /// The mean distance of the particles inside the sphere from the nearest sheet: planes
    /// square to the undirected look's axis, its spacing apart.
    static func offSheets(_ positions: [SIMD4<Float>]) -> Float {
        let geometry = LookDirector.Geometry()
        var sum: Float = 0
        var count: Float = 0
        for p in positions where simd_length(SIMD3(p.x, p.y, p.z)) < FlockRenderer.sphereRadius {
            let along = simd_dot(SIMD3(p.x, p.y, p.z), geometry.axis) / geometry.spacing
            sum += abs(along - along.rounded()) * geometry.spacing
            count += 1
        }
        return sum / max(count, 1)
    }

    @Test func sheetsGatherTheFlockOntoPlanes() throws {
        let ribbons = Self.offSheets(try Self.run(.ribbons).readPositions())
        let sheets = Self.offSheets(try Self.run(.sheets).readPositions())
        // Spread evenly, the mean distance is a quarter of the spacing.
        #expect(sheets < 0.5 * ribbons, "\(sheets) against \(ribbons)")
        #expect(sheets < 0.25 * LookDirector.Geometry().spacing / 2)
    }

    /// How far the particles' spread differs from its mirror image across the plane that
    /// splits the camera's view left from right, as a share: the counts in a coarse grid
    /// against the counts in the mirrored cells.
    static func asymmetry(_ renderer: FlockRenderer) throws -> Float {
        let positions = try renderer.readPositions()
        let view = try #require(renderer.lastStep).viewProjection
        let normal = simd_normalize(SIMD3(view.columns.0.x, view.columns.1.x, view.columns.2.x))
        let cells = 6
        var counts = [Float](repeating: 0, count: cells * cells * cells)
        func cell(_ p: SIMD3<Float>) -> Int? {
            let index = (p / (2 * FlockRenderer.sphereRadius) + 0.5) * Float(cells)
            let i = SIMD3<Int>(
                Int(index.x.rounded(.down)), Int(index.y.rounded(.down)),
                Int(index.z.rounded(.down)))
            guard (0..<cells).contains(i.x), (0..<cells).contains(i.y), (0..<cells).contains(i.z)
            else { return nil }
            return (i.z * cells + i.y) * cells + i.x
        }
        var images: [Int] = []
        for p in positions {
            let point = SIMD3(p.x, p.y, p.z)
            let image = point - 2 * simd_dot(point, normal) * normal
            guard let here = cell(point), let there = cell(image) else { continue }
            counts[here] += 1
            images.append(there)
        }
        var mirrored = [Float](repeating: 0, count: counts.count)
        for there in images { mirrored[there] += 1 }
        let total = counts.reduce(0, +)
        return zip(counts, mirrored).map { abs($0 - $1) }.reduce(0, +) / max(total, 1)
    }

    @Test func theMirrorMakesTheFlockItsOwnImage() throws {
        let ribbons = try Self.asymmetry(try Self.run(.ribbons))
        let mirror = try Self.asymmetry(try Self.run(.mirror))
        #expect(mirror < 0.5 * ribbons, "\(mirror) against \(ribbons)")
    }

    /// The mirror's images land in a slab about its plane, not on the plane (ADR 0389).
    /// A haze's wind across the plane, as a calm look's carries the flock, steers each folded
    /// particle toward the plane from both sides; with half the flock folded, the folded
    /// particles counted in 0.01-wide bins within 0.2 of the plane have no bin past three
    /// times their mean. Fails if the fold reflects across the plane itself: the folded
    /// flock piles onto it, a straight line through the body, ten times the mean.
    @Test func theMirrorsImagesDontPileOnItsPlane() throws {
        let made = try FlockShapeTests.live(.mirror, frames: 1, particles: Self.particles) {
            $0.tuning[.cameraOrbit] = 0
        }
        let normal = try Self.foldNormal(made)
        made.ambience.mirror = 0.5
        made.ambience.steer = 2
        made.ambience.windAxis = -normal
        made.ambience.windSpeed = 0.3
        // Few layers, slid so the wind blows one way through the whole sphere.
        made.ambience.layerAxis = simd_normalize(simd_cross(normal, SIMD3(0, 0.3, 1)))
        made.ambience.layers = 0.5
        made.ambience.layerPhase = SIMD2(repeating: .pi / 2)
        for _ in 0..<480 {
            let commands = try #require(made.makeCommandBuffer())
            made.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
            commands.commit()
            commands.waitUntilCompleted()
        }
        let step = try #require(made.lastStep)
        #expect(step.fold.x == 0.5)
        var bins = [Float](repeating: 0, count: 40)
        for p in try made.readPositions() {
            let point = SIMD3(p.x, p.y, p.z)
            let pick = p.w * 104.729 - (p.w * 104.729).rounded(.down)
            let bin = Int(((simd_dot(point, normal) + 0.2) / 0.01).rounded(.down))
            guard pick < step.fold.x, bins.indices.contains(bin) else { continue }
            bins[bin] += 1
        }
        let mean = bins.reduce(0, +) / Float(bins.count)
        print("MIRROR folded across its plane \(bins)")
        #expect(bins.max()! < 3 * mean, "most \(bins.max()!) against a mean of \(mean)")
    }

    /// The normal of the mirror's plane that splits the camera's view left from right, from
    /// the last step's view with the aim's shift taken off, as the fold finds it.
    static func foldNormal(_ renderer: FlockRenderer) throws -> SIMD3<Float> {
        let step = try #require(renderer.lastStep)
        let view = step.viewProjection
        let columns = [view.columns.0, view.columns.1, view.columns.2]
        return simd_normalize(SIMD3(columns.map { $0.x - step.body.y * $0.w }))
    }

    /// The share of lit particles whose color is saturated, and the mean light.
    static func colors(_ lights: [SIMD4<Float>]) -> (saturated: Float, mean: SIMD3<Float>) {
        var saturated: Float = 0
        var lit: Float = 0
        var sum = SIMD3<Float>.zero
        for light in lights {
            let rgb = SIMD3(light.x, light.y, light.z)
            sum += rgb
            let top = rgb.max()
            guard top > 1e-4 else { continue }
            lit += 1
            if (top - rgb.min()) / top > 0.6 { saturated += 1 }
        }
        return (saturated / max(lit, 1), sum / Float(max(lights.count, 1)))
    }

    /// Mono is mostly gray with a few saturated, and every palette colors the flock its own
    /// way.
    @Test func thePalettesColorTheFlockDifferently() throws {
        var means: [Palette: SIMD3<Float>] = [:]
        for palette in Palette.picks {
            let measured = Self.colors(try Self.run(palette: palette, frames: 120).readLights())
            means[palette] = measured.mean
            if palette == .mono {
                #expect(measured.saturated > 0.005 && measured.saturated < 0.12, "\(measured)")
            }
        }
        for (first, a) in means {
            for (second, b) in means where first.rawValue < second.rawValue {
                let scale = max(simd_length(a), simd_length(b))
                #expect(simd_length(a - b) > 0.05 * scale, "\(first) and \(second): \(a), \(b)")
            }
        }
    }

    /// A calm haze's particles are mostly white or gray, a few of them saturated through,
    /// whatever the palette (99l): the owner's "mostly black and white with small bits of
    /// extreme saturated streaks".
    @Test func aCalmHazeLeansWhiteWithAFewSaturatedSpecks() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: Self.particles)
        renderer.tuning[.director] = 0
        renderer.tuning.silenceSwarm()
        renderer.tuning[.palette] = Double(Palette.allCases.firstIndex(of: .hues)!)
        renderer.ambience.white = Ambience.calmWhite
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<120 {
            renderer.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        let lights = try renderer.readLights().map { SIMD3($0.x, $0.y, $0.z) }
            .filter { $0.max() > 1e-4 }
        let whiteness = lights.map { $0.min() / $0.max() }.sorted()
        let saturated = Float(whiteness.filter { $0 < 0.1 }.count) / Float(lights.count)
        #expect(whiteness[whiteness.count / 2] > 0.8, "median \(whiteness[whiteness.count / 2])")
        #expect(saturated > 0.01 && saturated < 0.09, "\(saturated)")
    }

    /// The power law makes most particles faint and a few very bright, the bright law the
    /// opposite; the mean light stays near the same.
    @Test func theBrightnessLawsSpreadTheLight() throws {
        func spread(_ law: BrightnessLaw) throws -> (mean: Float, brightShare: Float) {
            let lights = try Self.run(law: law, frames: 120).readLights()
            let values = lights.map { SIMD3($0.x, $0.y, $0.z).max() }
            let mean = values.reduce(0, +) / Float(values.count)
            let bright = values.filter { $0 > 2 * mean }.count
            return (mean, Float(bright) / Float(values.count))
        }
        let even = try spread(.even)
        let power = try spread(.power)
        let bright = try spread(.bright)
        #expect(power.brightShare > 2 * even.brightShare + 0.05, "\(power) against \(even)")
        #expect(bright.brightShare < power.brightShare)
        for law in [power, bright] {
            #expect(abs(law.mean / even.mean - 1) < 0.35, "\(law.mean) against \(even.mean)")
        }
    }

    /// The takeover zooms the camera in and spreads the flock into a field drawn with larger
    /// sprites: the uniforms carry its weight and a nearer camera.
    @Test func theTakeoverZoomsIntoAField() throws {
        let ribbons = try #require(try Self.run(.ribbons, frames: 2).lastStep)
        let takeover = try #require(try Self.run(.takeover, frames: 2).lastStep)
        #expect(ribbons.axis.w == 0 && takeover.axis.w == 1)
        let zoom = Float(Tune.takeoverZoom.defaultValue)
        let near = takeover.view.z + FlockRenderer.sphereRadius
        let far = ribbons.view.z + FlockRenderer.sphereRadius
        #expect(abs(near / far - zoom) < 1e-4, "\(near) against \(far)")
    }

    /// N's mingle (ADR 0281) and the director's values for it reach the steer pass's
    /// uniforms, and the steer kernel runs it: the share, the clock of sides, each side's
    /// forces, the loosening and the switch time are the director's frame's, the switch time
    /// the orchestrator's and not the panel's, and the flock stays finite.
    @Test func aMingleReachesTheSteerPass() throws {
        let made = try FlockRenderer(device: FlockRenderer.systemDevice(), particleCount: 4096)
        made.tuning[.mingleEdge] = 0.3
        made.tuning[.mingleLoose] = 0.6
        // A track's first minute, so the orchestrated values have wandered off the panel's.
        for index in 0..<240 {
            _ = made.director.step(
                features: .untapped, occupancy: nil, dt: 0.25, base: made.tuning,
                position: Double(index) / 4)
        }
        let commands = try #require(made.makeCommandBuffer())
        made.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands)
        made.nextLook()
        let length = try #require(made.director.mingleState?.length)
        #expect(length > 1, "\(length)")
        for _ in 0..<120 { made.encodeStep(features: .untapped, dt: 1.0 / 60, on: commands) }
        commands.commit()
        commands.waitUntilCompleted()
        #expect(commands.error == nil, "\(String(describing: commands.error))")
        let mingle = try #require(made.direction?.mingle)
        let u = try #require(made.lastStep)
        #expect(mingle.isActive && mingle.share > 0 && mingle.looseness > 0, "\(mingle)")
        #expect(u.mingle == SIMD4(mingle.share, 1, mingle.turns, mingle.toShape))
        #expect(u.mingleFrom == mingle.from.forces && u.mingleTo == mingle.to.forces)
        #expect(u.formFrom == mingle.from.form && u.formTo == mingle.to.form)
        let edge = try #require(made.direction?.orchestrated.mingleEdge)
        #expect(abs(edge - 0.3) > 1e-3, "\(edge), the panel's")
        #expect(
            u.mingleShapes == SIMD4(mingle.from.shapes, mingle.to.shapes, mingle.looseness, edge))
        let positions = try made.readPositions()
        #expect(positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
    }

    /// The share of a sphere's flock moving at under a fifth of the median speed it has with
    /// no mingle, after a second at the middle of a mingle `setup` sets in the steer pass.
    static func stalled(_ setup: @escaping (inout FlockUniforms) -> Void) throws -> (
        Float, Float
    ) {
        func speeds(_ mingle: Bool) throws -> [Float] {
            let made = try FlockShapeTests.live(.sphere, frames: 120, particles: 4096)
            if mingle { made.steerUniforms = setup }
            try OrganicShapeTests.step(made, frames: 60)
            let before = try made.readVelocities()
            try OrganicShapeTests.step(made, frames: 1)
            return zip(try made.readVelocities(), before).map {
                simd_length(SIMD3($0.x - $1.x, $0.y - $1.y, $0.z - $1.z))
            }
        }
        let plain = try speeds(false).sorted()
        let floor = 0.2 * plain[plain.count / 2]
        func share(_ speeds: [Float]) -> Float {
            Float(speeds.filter { $0 < floor }.count) / Float(speeds.count)
        }
        return (share(plain), share(try speeds(true)))
    }

    /// Halfway through a mingle between a free flock and a shape, the particles on the free
    /// look's side flock freely, whichever way the change runs: none is held to the empty
    /// slot, where the steering gives way and nothing pulls, and stalls there.
    @Test func aMinglesFreeSideKeepsMoving() throws {
        // Each side's shape weight against the blend's, half the sphere's: twice it on the
        // shape's side, none on the free one.
        func mingle(_ u: inout FlockUniforms, to: Float) {
            u.mingle = SIMD4(0.5, 1, 0, to)
            u.mingleShapes = to < 0 ? SIMD4(2, 0, 0, 0.12) : SIMD4(0, 2, 0, 0.12)
        }
        // Into the sphere: its slot is the new look's.
        let into = try Self.stalled { u in mingle(&u, to: u.shapeKinds.x * 16 + u.shapeKinds.y) }
        // Out of it: the new look has no shape.
        let out = try Self.stalled { u in mingle(&u, to: -1) }
        for (plain, mingled) in [into, out] {
            #expect(mingled < plain + 0.05, "\(mingled) stalled against \(plain) with no mingle")
        }
    }

    /// How far a step in the mingle's kernel, where the mingle changes nothing, may put the
    /// flock from the step a kernel without its code takes from the same particles:
    /// `OrganicShapeTests.rounding`'s order. Measured 6e-8 here and 3e-8 on an M1 Pro, one
    /// ulp at that scale; a particle moves about 1e-2 a frame, the mingle's own change at
    /// its middle about 0.4.
    static let mingleSwitchRounding: Float = 1e-6

    /// The switch into and out of the mingle's steer kernel is invisible: a sphere's flock
    /// enters a mingle out of the sphere at share 0, or into it at share 1, for one frame,
    /// through `steer(for:)`'s own pick, and that frame and the next, back in the plain
    /// kernel, step as a flock that never mingles does, to `mingleSwitchRounding`. Further
    /// on, the flock's chaos grows any rounding, so only those steps are held.
    @Test(arguments: [Float(0), 1])
    func theMingleKernelSwitchIsInvisible(share: Float) throws {
        let made = try (0..<2).map { _ in
            try FlockShapeTests.live(.sphere, frames: 30, particles: 4_096)
        }
        let clock = OrganicShapeTests.Clock()
        made[0].steerUniforms = { u in
            guard clock.frame == 10 else { return }
            u.mingle = SIMD4(share, 1, 0, share > 0 ? u.shapeKinds.x * 16 + u.shapeKinds.y : -1)
        }
        made[0].steerKernel = { pipelines, u in
            let picked = pipelines.steer(for: u)
            clock.picked = picked
            return picked
        }
        // The other by the same pick, since the lean kernels round otherwise (ADR 0620).
        made[1].steerKernel = { pipelines, u in pipelines.steer(for: u) }
        var plain: MTLComputePipelineState?
        for frame in 0..<12 {
            for renderer in made { try OrganicShapeTests.step(renderer, frames: 1) }
            if frame == 0 { plain = clock.picked }
            #expect((clock.picked !== plain) == (frame == 10), "frame \(frame)")
            clock.frame += 1
            let apart = OrganicShapeTests.farthest(
                try made[0].readVelocities(), try made[1].readVelocities())
            let bound = frame < 10 ? 0 : Self.mingleSwitchRounding
            #expect(apart <= bound, "frame \(frame): \(apart) apart")
        }
    }

    /// Looking from above, the axis up through the center lands on the screen's center.
    @Test func fromAboveTheUpAxisIsTheCenter() {
        func onScreen(above: Float) -> SIMD2<Float> {
            let view = FlockRenderer.camera(
                angle: 0.7, distance: 4, fieldOfView: 1, aspect: 1, above: above)
            let clip = view * SIMD4(0, 0.8, 0, 1)
            return SIMD2(clip.x, clip.y) / clip.w
        }
        #expect(simd_length(onScreen(above: 1)) < 0.1)
        #expect(simd_length(onScreen(above: 0)) > 0.2)
    }
}
