import Foundation
import Testing
import simd

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// Rule 16 for the rebuilt field forms (item 12, the part ADR 0331 and ADR 0381 left open):
/// what a drawn frame shows of the mirror's planes, the tunnel's walls, the columns' pillars
/// and the rings' hoops against each one's own guide, which a field form has in place of
/// places. It reports numbers and bounds nothing: `Note17Stills` writes them to `fieldform.tsv`.
enum FieldFormSight {
    /// The radius, in shape radii, of the tube drawn round a curve guide (the pillars' and
    /// the hoops'), as `Note17Stills.figure` draws round the knot's curve.
    static let tube: Float = 0.1

    /// A form's guide: Swift twins of `FlockOrganicShaders.organicMirror`, `organicTunnel`,
    /// `organicPillars` and `organicHoops`, and of the nova's core, the warp left out, in the
    /// shape's local space.
    struct Guide {
        /// The shader's code of the form (`ShapeKind`): 12 the nova, 15 to 18 the rebuilt.
        var kind: Int
        var radius: Float
        /// The showing's proportions (`shapeForm`'s x and y), the spin, the cover's travel
        /// and the nova's breath.
        var form: SIMD2<Float>
        var spin: Float
        var travel: Float
        var nova: Float = 0

        static let kinds: Set<Int> = [12, 15, 16, 17, 18]

        /// The guide of the form `step` shows first; nil for a kind not in `kinds`.
        init?(_ step: FlockUniforms) {
            let kind = Int(step.shapeKinds.x + 0.5)
            guard Self.kinds.contains(kind) else { return nil }
            self.init(
                kind: kind, radius: step.shapeWeights.z,
                form: SIMD2(step.shapeForm.x, step.shapeForm.y), spin: step.shapeParams.w,
                travel: step.organicD.y, nova: step.nova.x)
        }

        init(
            kind: Int, radius: Float, form: SIMD2<Float>, spin: Float, travel: Float,
            nova: Float = 0
        ) {
            (self.kind, self.radius, self.form, self.spin, self.travel, self.nova) =
                (kind, radius, form, spin, travel, nova)
        }

        /// The mirror's plane `k` (1 or -1): its normal, the way across it and the line the
        /// two cross on.
        func plane(_ k: Float) -> (n: SIMD3<Float>, across: SIMD3<Float>, line: SIMD3<Float>) {
            let lean = 0.7 * (1 + form.x)
            let tilt = SIMD2(cos(lean), sin(lean))
            let side = SIMD3<Float>(0, cos(spin), sin(spin))
            return (
                SIMD3<Float>(tilt.x, 0, 0) + k * tilt.y * side,
                SIMD3<Float>(tilt.y, 0, 0) - k * tilt.x * side,
                SIMD3<Float>(0, -sin(spin), cos(spin))
            )
        }

        /// The mirror's plane `k` at `at` across and along it, the disc's edge holding it.
        func onPlane(_ k: Float, _ at: SIMD2<Float>) -> SIMD3<Float> {
            let (n, across, line) = plane(k)
            let held = at * min(1, 1.1 * radius / max(simd_length(at), 1e-4 * radius))
            let bow =
                0.12 * radius * (1 + form.y)
                * sin(2.2 * held.x / radius + travel + 1.05 * (1 - k))
            return held.x * across + held.y * line + bow * n
        }

        /// The tunnel's axis at `x` along it, across it.
        func tunnelAxis(_ x: Float) -> SIMD2<Float> {
            let bend = 0.3 * (1 + form.x)
            let phase = SIMD2<Float>(1.3, 0.9) * (x / radius) + SIMD2(0, 1.9)
            return radius * bend * SIMD2(sin(phase.x), 0.7 * sin(phase.y))
        }

        /// Pillar `i`'s point at `x` along the axis, held to its reach.
        func pillar(_ i: Int, _ x: Float) -> SIMD3<Float> {
            let k = Float(i)
            let scatter = 1 + form.x
            let angle = 2.39996 * k + spin
            let fraction = (0.618034 * k + 0.3).truncatingRemainder(dividingBy: 1)
            let out =
                1.2 * radius * ((k + 0.5) / 3).squareRoot()
                * (1 + 0.25 * scatter * (fraction - 0.5))
            let reach =
                1.4 * radius
                * (0.8 + 0.2 * (0.754878 * k + 0.2).truncatingRemainder(dividingBy: 1))
            let held = min(max(x, -reach), reach)
            let phase = 1.6 * held / radius + 1.7 * k + travel
            let center =
                out * SIMD2(cos(angle), sin(angle))
                + 0.1 * radius * scatter * SIMD2(sin(phase), cos(1.3 * phase))
            return SIMD3(held, center.x, center.y)
        }

        /// Hoop `i`'s center, normal and the two ways across its plane.
        func hoop(_ i: Int) -> (
            center: SIMD3<Float>, n: SIMD3<Float>, e1: SIMD3<Float>,
            e2: SIMD3<Float>
        ) {
            let k = Float(i)
            let around = 2.39996 * k + spin
            let tilt = (0.45 + 0.3 * k) * (1 + form.x)
            let n = SIMD3(cos(tilt), sin(tilt) * cos(around), sin(tilt) * sin(around))
            let away = simd_normalize(SIMD3(sin(1.9 * k + 0.5), cos(around + 2), sin(around + 2)))
            let ref: SIMD3<Float> = abs(n.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)
            let e1 = simd_normalize(simd_cross(n, ref))
            return (radius * (i < 2 ? 0.2 : 0.6) * away, n, e1, simd_cross(n, e1))
        }

        /// Hoop `i`'s point at `theta` round it.
        func onHoop(_ i: Int, _ theta: Float) -> SIMD3<Float> {
            let (center, _, e1, e2) = hoop(i)
            let r =
                radius * (i < 2 ? 0.8 : 0.4) * (1 + form.y)
                * (1 + 0.1 * sin(3 * theta + travel + 2.1 * Float(i)))
            return center + r * (cos(theta) * e1 + sin(theta) * e2)
        }

        /// The guide's point nearest `q`.
        func nearest(_ q: SIMD3<Float>) -> SIMD3<Float> {
            func closest(_ points: [SIMD3<Float>]) -> SIMD3<Float> {
                points.min { simd_distance_squared($0, q) < simd_distance_squared($1, q) }!
            }
            switch kind {
            case 12:
                return simd_normalize(q) * 0.4 * radius * (1 + nova)
            case 15:
                let (_, across, line) = plane(1)
                let lean = 0.7 * (1 + form.x)
                let side = SIMD3<Float>(0, cos(spin), sin(spin))
                let lengthwise = cos(lean) * q.x
                let sideways = sin(lean) * simd_dot(q, side)
                let k: Float = abs(lengthwise + sideways) <= abs(lengthwise - sideways) ? 1 : -1
                let way = k == 1 ? across : plane(-1).across
                return onPlane(k, SIMD2(simd_dot(q, way), simd_dot(q, line)))
            case 16:
                // The tube's length, its axis's waves and their bend go by the shape's radius,
                // its girth by the tube's own, as `organicTunnel` has them.
                let x = min(max(q.x, -1.3 * radius), 1.3 * radius)
                let center = tunnelAxis(x)
                let across = SIMD2(q.y, q.z) - center
                let out =
                    simd_length(across) > 1e-4 * radius ? simd_normalize(across) : SIMD2(1, 0)
                let on = center + 0.45 * radius * (1 + form.y) * out
                return SIMD3(x, on.x, on.y)
            case 17:
                return closest((0..<3).map { pillar($0, q.x) })
            default:
                return closest(
                    (0..<4).map { i in
                        let (center, n, e1, e2) = hoop(i)
                        let v = q - center
                        let flat = v - simd_dot(v, n) * n
                        let out = simd_length(flat) > 1e-4 * radius ? simd_normalize(flat) : e1
                        return onHoop(i, atan2(simd_dot(out, e2), simd_dot(out, e1)))
                    })
            }
        }

        /// The form's figure: points over the mirror's discs and the tunnel's wall, and a tube
        /// of `tube` radii round each pillar and hoop. Nil for the nova, which has no figure
        /// of its own here.
        func figure() -> [SIMD3<Float>]? {
            var points: [SIMD3<Float>] = []
            /// A ring of `tube` radii round a curve's `at`, square to its `slope`.
            func ring(_ at: SIMD3<Float>, _ slope: SIMD3<Float>) {
                let way = simd_normalize(slope)
                let ref: SIMD3<Float> = abs(way.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)
                let side = simd_normalize(simd_cross(way, ref))
                let up = simd_cross(way, side)
                for index in 0..<8 {
                    let angle = 2 * Float.pi * Float(index) / 8
                    points.append(at + tube * radius * (cos(angle) * side + sin(angle) * up))
                }
            }
            switch kind {
            case 15:
                for k: Float in [1, -1] {
                    for i in -60...60 {
                        for j in -60...60 {
                            let at = 1.1 * radius * SIMD2(Float(i), Float(j)) / 60
                            if simd_length(at) <= 1.1 * radius { points.append(onPlane(k, at)) }
                        }
                    }
                }
            case 16:
                let tube = 0.45 * radius * (1 + form.y)
                for i in 0...240 {
                    let x = 1.3 * radius * (Float(i) / 120 - 1)
                    let center = tunnelAxis(x)
                    for j in 0..<96 {
                        let angle = 2 * Float.pi * Float(j) / 96
                        let on = center + tube * SIMD2(cos(angle), sin(angle))
                        points.append(SIMD3(x, on.x, on.y))
                    }
                }
            case 17:
                for i in 0..<3 {
                    for step in 0...600 {
                        // Past its reach a pillar's point holds at its end, so ends repeat.
                        let x = 1.4 * radius * (Float(step) / 300 - 1)
                        let at = pillar(i, x)
                        let ahead = pillar(i, x + 1e-3 * radius)
                        ring(at, ahead == at ? SIMD3(1, 0, 0) : ahead - at)
                    }
                }
            case 18:
                for i in 0..<4 {
                    for step in 0..<720 {
                        let theta = 2 * Float.pi * Float(step) / 720
                        ring(onHoop(i, theta), onHoop(i, theta + 1e-3) - onHoop(i, theta))
                    }
                }
            default:
                return nil
            }
            return points
        }
    }

    /// The shape's frame for `step`: world to the guide's local space and back, as
    /// `organicField` takes it, the thrown centre and where the form stands included.
    struct Space {
        let a: SIMD3<Float>
        let b: SIMD3<Float>
        let c: SIMD3<Float>
        let origin: SIMD3<Float>

        init(_ step: FlockUniforms) {
            (a, b, c) = ShapeLegibilityTests.frame(step)
            let stand =
                step.shapeWeights.z * SIMD3(step.organicF.x, step.organicF.y, step.organicF.z)
            origin =
                SIMD3(step.thrown.x, step.thrown.y, step.thrown.z) + stand.x * a + stand.y * b
                + stand.z * c
        }

        func local(_ world: SIMD3<Float>) -> SIMD3<Float> {
            let from = world - origin
            return SIMD3(simd_dot(from, a), simd_dot(from, b), simd_dot(from, c))
        }

        func world(_ local: SIMD3<Float>) -> SIMD3<Float> {
            origin + local.x * a + local.y * b + local.z * c
        }
    }

    /// The shares of the flock within a tenth and a quarter of a radius of the guide of the
    /// form `step` shows, every `stride`th particle; nil for a kind not in `Guide.kinds`.
    static func near(_ step: FlockUniforms, _ positions: [SIMD4<Float>], stride every: Int = 64)
        -> SIMD2<Float>?
    {
        guard let guide = Guide(step) else { return nil }
        let space = Space(step)
        var (tenth, quarter, count) = (0, 0, 0)
        for index in stride(from: 0, to: positions.count, by: every) {
            let q = space.local(SIMD3(positions[index].x, positions[index].y, positions[index].z))
            let d = simd_distance(q, guide.nearest(q))
            if d < 0.1 * guide.radius { tenth += 1 }
            if d < 0.25 * guide.radius { quarter += 1 }
            count += 1
        }
        return SIMD2(Float(tenth), Float(quarter)) / Float(max(count, 1))
    }

    /// What a frame shows of a rebuilt field form.
    struct Seen: CustomStringConvertible {
        /// The share of the figure's points in the frame.
        var framed: Float
        /// Silhouette: the share of the frame's light on the figure's silhouette, and the
        /// share of the silhouette's pixels lit.
        var inside: Float
        var filled: Float
        /// Holes: the frame's light per pixel in the silhouette's holes against per pixel on
        /// it; nil with under 30 hole pixels. And how many there are.
        var holes: Float?
        var holePixels: Int
        /// Depth: the held particles' (within a quarter radius of the guide) mean light on
        /// the half nearer the camera than the form's center against the farther half; nil
        /// with none lit on the far half. And their mean light in four bands of depth across
        /// them, nearest first, over the four bands' mean.
        var depth: Float?
        var bands: [Float]
        /// The shares of the flock within a tenth and a quarter of a radius of the guide.
        var tenth: Float
        var quarter: Float
        /// The share of the figure's points past the bound's reach (`reach.x`) from its
        /// center, where the bound's spring holds the flock off them, and the shape's radius
        /// over that reach.
        var past: Float = 0
        var radius: Float = 0

        var description: String {
            String(
                format:
                    "framed %.2f inside %.2f filled %.2f holes %@ (%d px) depth %@ bands %@"
                    + " near %.3f/%.3f",
                framed, inside, filled, holes.map { String(format: "%.2f", $0) } ?? "-",
                holePixels, depth.map { String(format: "%.2f", $0) } ?? "-",
                bands.map { String(format: "%.2f", $0) }.joined(separator: "/"), tenth, quarter)
        }
    }

    /// What `pixels`, a 1920 by 1080 frame, shows of the rebuilt form `step` shows, read on
    /// the frame reduced to 320 by 180 by its brightest channel; nil for another kind. With
    /// `overlay`, the reduced frame is written there, its silhouette tinted red and its holes
    /// blue, to look at.
    static func seen(
        _ step: FlockUniforms, _ pixels: [Float], positions: [SIMD4<Float>],
        lights: [SIMD4<Float>], overlay: URL? = nil
    ) throws -> Seen? {
        guard let guide = Guide(step), let local = guide.figure() else { return nil }
        let space = Space(step)
        let points = local.map(space.world)
        let (width, height, scale) = (320, 180, 6)
        var light = [Float](repeating: 0, count: width * height)
        for y in 0..<(height * scale) {
            for x in 0..<(width * scale) {
                let index = 4 * (y * width * scale + x)
                light[(y / scale) * width + x / scale] +=
                    max(pixels[index], pixels[index + 1], pixels[index + 2])
                    / Float(scale * scale)
            }
        }
        let vp = step.viewProjection
        let inFrame = points.filter {
            ShapeLegibilityTests.pixel($0, vp, width: width, height: height) != nil
        }.count
        let shape = ShapeLegibilityTests.mask(points, vp, grow: 1, width: width, height: height)
        let wide = ShapeLegibilityTests.mask(points, vp, grow: 3, width: width, height: height)
        let gaps = ShapeLegibilityTests.holes(of: wide, width: width, height: height)
        var (total, inside, onShape, filled) = (Float(0), Float(0), 0, 0)
        var inHoles = SIMD2<Float>.zero
        for (index, value) in light.enumerated() {
            total += value
            if gaps[index] { inHoles += SIMD2(value, 1) }
            guard shape[index] else { continue }
            inside += value
            onShape += 1
            if value >= ShapeLegibilityTests.lit { filled += 1 }
        }
        if let overlay {
            var tinted = [Float](repeating: 1, count: 4 * width * height)
            for index in 0..<(width * height) {
                for channel in 0..<3 {
                    var sum: Float = 0
                    for dy in 0..<scale {
                        for dx in 0..<scale {
                            let x = (index % width) * scale + dx
                            let y = (index / width) * scale + dy
                            sum += pixels[4 * (y * width * scale + x) + channel]
                        }
                    }
                    tinted[4 * index + channel] = sum / Float(scale * scale)
                }
                if shape[index] { tinted[4 * index] += 0.12 }
                if gaps[index] { tinted[4 * index + 2] += 0.12 }
            }
            try StillImage.writePNG(
                StillImage.image(tinted, width: width, height: height), to: overlay)
        }
        let perShape = inside / Float(max(onShape, 1))
        let holes: Float? =
            inHoles.y >= 30 && perShape > 0 ? (inHoles.x / inHoles.y) / perShape : nil
        // The held particles' light by depth, every 16th particle.
        let center = (vp * SIMD4(space.origin, 1)).w
        let bound = SIMD3(step.thrown.x, step.thrown.y, step.thrown.z)
        var held: [(depth: Float, light: Float)] = []
        var (tenth, count) = (0, 0)
        for index in stride(from: 0, to: positions.count, by: 16) {
            let p = SIMD3(positions[index].x, positions[index].y, positions[index].z)
            let q = space.local(p)
            let d = simd_distance(q, guide.nearest(q))
            count += 1
            if d < 0.1 * guide.radius { tenth += 1 }
            guard d < 0.25 * guide.radius else { continue }
            let light = max(lights[index].x, lights[index].y, lights[index].z)
            held.append(((vp * SIMD4(p, 1)).w, light))
        }
        var near = SIMD2<Float>.zero
        var far = SIMD2<Float>.zero
        for particle in held {
            if particle.depth < center {
                near += SIMD2(particle.light, 1)
            } else {
                far += SIMD2(particle.light, 1)
            }
        }
        let depth: Float? = far.x > 0 && near.y > 0 ? (near.x / near.y) / (far.x / far.y) : nil
        var bands = [SIMD2<Float>](repeating: .zero, count: 4)
        if let low = held.map(\.depth).min(), let high = held.map(\.depth).max(), high > low {
            for particle in held {
                bands[min(Int(4 * (particle.depth - low) / (high - low)), 3)] +=
                    SIMD2(particle.light, 1)
            }
        }
        let means = bands.map { $0.y > 0 ? $0.x / $0.y : 0 }
        let mean = means.reduce(0, +) / 4
        return Seen(
            framed: Float(inFrame) / Float(max(points.count, 1)),
            inside: inside / max(total, 1e-6), filled: Float(filled) / Float(max(onShape, 1)),
            holes: holes, holePixels: Int(inHoles.y), depth: depth,
            bands: means.map { mean > 0 ? $0 / mean : 0 },
            tenth: Float(tenth) / Float(max(count, 1)),
            quarter: Float(held.count) / Float(max(count, 1)),
            past: Float(points.filter { simd_distance($0, bound) > step.reach.x }.count)
                / Float(max(points.count, 1)), radius: guide.radius / step.reach.x)
    }
}

/// The figure `FieldFormSight` reads a frame against lies on the form's guide: a surface's
/// points are their own nearest guide points, and a curve's tube stands its radius off it.
@Suite struct FieldFormSightTests {
    @Test(arguments: [15, 16, 17, 18])
    func eachFiguresPointsLieOnTheGuide(_ kind: Int) throws {
        let guide = FieldFormSight.Guide(
            kind: kind, radius: 0.3, form: SIMD2(0.2, -0.1), spin: 0.7, travel: 1.3)
        let figure = try #require(guide.figure())
        #expect(figure.count > 1000)
        let off = figure.map { simd_distance($0, guide.nearest($0)) / guide.radius }
        // Where a tube comes within its radius of another curve, or a plane's point lies
        // nearer the other plane, the nearest point is the other's, so this takes the median.
        let median = off.sorted()[off.count / 2]
        let wanted: Float = kind >= 17 ? FieldFormSight.tube : 0
        #expect(abs(median - wanted) < 1e-3, "\(kind): median \(median) radii off")
    }
}
