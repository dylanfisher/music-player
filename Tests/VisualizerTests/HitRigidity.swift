import Foundation
import Testing
import simd

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// How rigidly an answer to a hit moves the flock (ADR 0370), opt-in:
/// `VISUALIZER_HIT_STILLS=<folder> VISUALIZER_HIT_RIGID=<bar or a corpus id>
/// VISUALIZER_RIGID_EVENT=<event> ./scripts/test --filter HitStills`. Two runs of the generated
/// bar or the track, every lever at its default, step alike up to the frame before the first
/// event at or after `VISUALIZER_HIT_AT` seconds (10 on the bar, 30 on a track); from there the
/// second runs with the event's answer at 0. A particle's displacement is where it is in the
/// first run less where it is in the second, the answer's own move. At each frame of the strip
/// the table gives its size, the share of it a translation of the whole flock explains, and
/// the share the best affine map of where the particles were before the event explains, which
/// a shear, a skew, a scale or a turn of the whole body holds whole: 1 is a body moving as one
/// sheet, near 0 particles moved each their own way. The frames of both runs are in
/// `<id>-<event>.png`, the table in `<id>-<event>-rigid.txt`, with each run's own motion from
/// the frame before the event (`ownMotion`), which shows a body swelling as one sheet (ADR
/// 0398). `VISUALIZER_RIGID_FRAMES`, frames after the event joined by commas, sets the strip's
/// frames. `VISUALIZER_SNARE_SPRAY=<scheme>,<size>,<spread>,<turn in degrees>` holds the
/// snare's spray (ADR 0430) at that draw in both runs, its files named by it too.
/// `VISUALIZER_CORPUS_TUNE`, `name=value` pairs split by commas, sets those levers in both runs,
/// for a lever's before and after. `VISUALIZER_SNARE_PART=<kind or highlights>` holds the part
/// of the body the snare takes (ADR 0442) from the frame before the hit, the whole body before
/// it, and has it take the body, not the swimmers, in both runs; the table then gives too the
/// share of the flock thrown (moved over `thrownFloor`) and the affine share of those
/// particles' moves alone. Past 250,000 particles the figures read an even sample of them (`measuredEvery`).
extension HitStills {
    /// An answer whose move is measured: the values that make it, at 0 in the second run, and
    /// whether it starts in a step of `direction`, given whether it did in the step before.
    struct RigidEvent: Sendable {
        var tunes: [Tune]
        var starts: @Sendable (Direction) -> Bool
    }

    static let rigidEvents: [String: RigidEvent] = [
        "snare": RigidEvent(tunes: [.snareTwist]) { $0.snareTwist != 0 },
        "kick": RigidEvent(tunes: [.kickWave, .thump, .kickThrow]) { $0.kickWave > 0 },
        "hat": RigidEvent(tunes: [.hatSparkle]) { $0.hatSparkle > 0 },
        "release": RigidEvent(tunes: [.buildRelease]) { $0.release > 0 },
        "rise": RigidEvent(tunes: [.buildRise]) { $0.rise > 0.01 },
        "breath": RigidEvent(tunes: [.pulseBreath]) { $0.breath.x > 0.01 },
        "burst": RigidEvent(tunes: [.burstKick]) { $0.burst > 0 && $0.burstShock },
        "bassReturn": RigidEvent(tunes: [.bassReturn]) { $0.bassReturn > 0 },
    ]

    /// The strip's frames after the event: about 0, 17, 33, 50, 67, 100, 150, 250 and 400 ms.
    static var rigidFrames: [Int] {
        environment["VISUALIZER_RIGID_FRAMES"].map {
            $0.split(separator: ",").compactMap { Int($0) }
        } ?? [0, 1, 2, 3, 4, 6, 9, 15, 24]
    }

    /// The spray `VISUALIZER_SNARE_SPRAY` holds, nil for the director's own.
    static var pinnedSpray: SnareSpray.Draw? {
        get throws {
            guard let text = environment["VISUALIZER_SNARE_SPRAY"] else { return nil }
            let parts = text.split(separator: ",").map(String.init)
            let scheme = try #require(parts.first.flatMap(SnareSpray.Scheme.init), "\(text)")
            let numbers = parts.dropFirst().compactMap(Float.init)
            try #require(numbers.count == 3, "\(text)")
            return SnareSpray.Draw(
                scheme: scheme, turn: numbers[2] * .pi / 180, size: numbers[0],
                spread: numbers[1])
        }
    }

    /// The part `VISUALIZER_SNARE_PART` holds, nil for the director's own; `highlights` holds
    /// the whole body's kind with its edges lit in place of the throw.
    static var pinnedPart: SnareParts.Kind? {
        get throws {
            try environment["VISUALIZER_SNARE_PART"].map {
                $0 == "highlights" ? .whole : try #require(SnareParts.Kind(rawValue: $0), "\($0)")
            }
        }
    }

    /// The particles the figures read, every this many: past 250,000 a sample of about that
    /// many, evenly by index, so a run at 2,000,000 isn't held up for minutes by the fits.
    static var measuredEvery: Int { max(particles / 250_000, 1) }

    /// A move under this, in radii, is not a throw.
    static let thrownFloor: Float = 0.002

    /// Holds `render`'s director to `spray` and, with a `part`, the snare to the body and to
    /// the whole of it up to the hit's frame and to `part` from it, so two runs held to two
    /// parts step alike up to the hit; each nil for its own draw.
    static func pin(
        _ render: CorpusRender, spray: SnareSpray.Draw?, part: SnareParts.Kind?, hit: Bool
    ) {
        render.renderer.director.heardSnare.spray.pinned = spray
        guard let part else { return }
        render.renderer.director.heardSnare.parts.pinned = hit ? part : .whole
        render.renderer.director.heardSnare.parts.pinnedEdges =
            hit && environment["VISUALIZER_SNARE_PART"] == "highlights"
        render.renderer.director.heardSnare.target.pinned = .body
    }

    @Test func measureAnAnswersRigidity() throws {
        guard let id = Self.environment["VISUALIZER_HIT_RIGID"] else { return }
        let event = try #require(
            Self.rigidEvents[Self.environment["VISUALIZER_RIGID_EVENT"] ?? "snare"])
        let spray = try Self.pinnedSpray
        let part = try Self.pinnedPart
        let name =
            (Self.environment["VISUALIZER_RIGID_EVENT"] ?? "snare")
            + (Self.environment["VISUALIZER_SNARE_SPRAY"].map { "-" + $0 } ?? "")
            + (Self.environment["VISUALIZER_SNARE_PART"].map { "-part-" + $0 } ?? "")
        let out = URL(fileURLWithPath: try #require(Self.environment["VISUALIZER_HIT_STILLS"]))
        try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        let features: [LiveFeatures]
        let map: SongMap?
        let track: VisualizedTrack
        let seed: UInt32
        if id == "bar" {
            let temporary = FileManager.default.temporaryDirectory.appendingPathComponent(
                "visualizer-rigid-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(
                at: temporary, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: temporary) }
            let cache = try FeatureCache.decode(
                try Synthetic.make(in: temporary), framesPerSecond: Self.fps)
            features = CorpusRender.heard(cache, framesPerSecond: Self.fps)
            (map, seed) = (cache.map, 7)
            track = VisualizedTrack(title: "Hits", artist: "Test", genre: "Techno")
        } else {
            let entry = try #require(try CorpusManifest.load().tracks([id]).first)
            let loaded = try CorpusRenderTests.load(entry, hash: try FeatureCache.sourceHash())
            features = CorpusRender.heard(loaded.cache, framesPerSecond: Self.fps)
            (map, track, seed) = (loaded.cache.map, loaded.identity, loaded.seed)
        }
        let tuning = try SnapshotMoment.tuned(
            TuningValues(), Self.environment["VISUALIZER_CORPUS_TUNE"] ?? "")
        let asked =
            Self.environment["VISUALIZER_HIT_AT"].flatMap(Double.init) ?? (id == "bar" ? 10 : 30)
        // The event's first frame at or after `asked`, by a run that draws nothing.
        func firstEvent(after from: Double, draws: Bool, last: Int? = nil) throws -> Int? {
            var start: Int?
            var before = true
            let probe = try CorpusRender(
                particles: Self.particles, track: track, seed: seed, map: map, tuning: tuning)
            _ = try probe.run(
                features: features, framesPerSecond: Self.fps, last: last,
                draws: { _ in draws }, holds: { _ in draws },
                onStep: { frame, _ in
                    // The renderer makes its director at its first directed frame, so the
                    // spray is held again on each.
                    Self.pin(probe, spray: spray, part: part, hit: false)
                    guard start == nil, let direction = probe.renderer.direction else { return }
                    let now = event.starts(direction)
                    if now, !before, Double(frame) / Self.fps >= from { start = frame }
                    before = now
                })
            return start
        }
        // A run that draws nothing steps apart from one that draws every frame, but finds
        // about when the event comes, so the run that does draw every frame need not search
        // the whole track. Every frame is drawn and waited for in the runs measured, so the
        // director hears the GPU's counts at the same frames in each and they step alike.
        let near = try #require(
            try firstEvent(after: asked, draws: false), "no \(name) after \(asked) s")
        let from = max(asked, Double(near) / Self.fps - 2)
        let first = try #require(
            try firstEvent(after: from, draws: true, last: Int((from + 20) * Self.fps)),
            "no \(name) within 20 s of \(from) s")
        let frames = [first - 1] + Self.rigidFrames.map { first + $0 }
        let last = frames.max()! + 1
        // The two runs: positions and pictures at the strip's frames.
        // The director's values for the hit, at its frame in the first run.
        var values = ""
        func run(off: Bool) throws -> (
            positions: [[SIMD3<Float>]], strip: [(Int, [Float])], picture: [(Double, Double)]
        ) {
            let render = try CorpusRender(
                particles: Self.particles, track: track, seed: seed, map: map, tuning: tuning)
            var positions: [[SIMD3<Float>]] = []
            var strip: [(Int, [Float])] = []
            // The lit edge p99 (ADR 0400) and the fog at each frame of the strip.
            var picture: [(Double, Double)] = []
            var started = false
            _ = try render.run(
                features: features, framesPerSecond: Self.fps, last: last,
                draws: { _ in true }, holds: { _ in true },
                onHeld: { frame, _ in
                    guard frames.contains(frame) else { return }
                    let read = try render.renderer.readPositions()
                    positions.append(
                        stride(from: 0, to: read.count, by: Self.measuredEvery).map {
                            SIMD3(read[$0].x, read[$0].y, read[$0].z)
                        })
                    strip.append((frame, try render.pixels()))
                    let image = try render.reducedImage()
                    let (w, h) = (PictureDescriptors.width, PictureDescriptors.height)
                    picture.append(
                        (
                            PictureDescriptors(pixels: image, width: w, height: h).sharpness,
                            Fog.of(pixels: image, width: w, height: h)
                        ))
                },
                onStep: { frame, _ in
                    Self.pin(render, spray: spray, part: part, hit: frame >= first - 1)
                    if frame == first, let direction = render.renderer.direction {
                        started = event.starts(direction)
                        guard !off else { return }
                        let tuning = DirectedTuning(
                            base: render.renderer.tuning, direction: direction)
                        values = String(
                            format:
                                "kick %.2f, kick wave %.2f, Kick Wave Push %.2f, Thump Push %.2f, snare %.2f, Snare Twist Push %.2f, spray %@, part %@\n",
                            direction.kick, direction.kickWave, tuning.float(.kickWavePush),
                            tuning.float(.thumpPush), direction.snareTwist,
                            tuning.float(.snareTwistPush), "\(direction.snareSpray)",
                            "\(direction.snarePart)")
                    }
                    if off, frame == first - 1 {
                        for tune in event.tunes { render.renderer.tuning[tune] = 0 }
                    }
                })
            #expect(off || started, "the \(name) did not start at frame \(first) again")
            return (positions, strip, picture)
        }
        let on = try run(off: false)
        let without = try run(off: true)
        let hit = Double(first) / Self.fps
        let alike = zip(on.positions[0], without.positions[0]).allSatisfy { $0 == $1 }
        var text = String(
            format:
                "%@, %@ at %.3f s (frame %d), %d particles; the runs alike before it: %@\nms     rms move  translation  affine  light  thrown  affine thrown\n",
            id, name, hit, first, Self.particles, alike ? "yes" : "no")
        text = values + text
        for index in 1..<frames.count {
            let moves = zip(on.positions[index], without.positions[index]).map { $0 - $1 }
            let figure = Self.rigidity(moves, at: on.positions[0])
            let floor = Self.thrownFloor * FlockSpace.sphereRadius
            let thrown = zip(moves, on.positions[0]).filter { simd_length($0.0) > floor }
            let thrownAffine =
                thrown.count > 16 ? Self.rigidity(thrown.map(\.0), at: thrown.map(\.1)).affine : 0
            text += String(
                format: "%+4.0f  %9.4f  %11.2f  %6.2f  %5.3f  %6.3f  %6.2f\n",
                (Double(frames[index]) / Self.fps - hit) * 1000, figure.rms, figure.translation,
                figure.affine, Self.lightChange(on.strip[index].1, from: without.strip[index].1),
                Double(thrown.count) / Double(moves.count), thrownAffine)
        }
        for (label, runs) in [("on", on), ("off", without)] {
            let after = runs.picture.dropFirst()
            text += String(
                format: "%@: lit edge p99 %.4f, fog %.4f, the mean over the frames after it\n",
                label, after.map(\.0).reduce(0, +) / Double(after.count),
                after.map(\.1).reduce(0, +) / Double(after.count))
            text +=
                "\(label), its own motion: ms  rms move  affine  radius  r25    r50    r90    dark\n"
            for index in 0..<frames.count {
                text += String(
                    format: "%+5.0f  %8.4f  %6.2f  %6.3f  %5.3f  %5.3f  %5.3f  %4.2f\n",
                    arguments: [(Double(frames[index]) / Self.fps - hit) * 1000]
                        + Self.ownMotion(
                            runs.positions[index], from: runs.positions[0],
                            pixels: runs.strip[index].1))
            }
        }
        try text.write(
            to: out.appendingPathComponent("\(id)-\(name)-rigid.txt"), atomically: true,
            encoding: .utf8)
        print(text)
        let folder = out.appendingPathComponent("\(id)-\(name)-strip", isDirectory: true)
        let rows =
            try Self.rows(Array(on.strip.dropFirst()), hit: hit, name: "on", folder: folder)
            .flatMap { $0 }
        let offRows = try Self.rows(
            Array(without.strip.dropFirst()), hit: hit, name: "no \(name)", folder: folder
        ).flatMap { $0 }
        try StillImage.writePNG(
            try DropStills().sheet(
                [rows, offRows],
                title: String(
                    format:
                        "%@ %@ at %.3f s: every lever at its default (top), its answer at 0 (bottom)",
                    id, name, hit)),
            to: out.appendingPathComponent("\(id)-\(name).png", isDirectory: false))
    }

    /// How much the answer changed the frame's light: the rms of the change in each pixel's
    /// luminance between `on` and `off` (RGBA), over the mean luminance of `off`.
    static func lightChange(_ on: [Float], from off: [Float]) -> Double {
        var (squares, total) = (0.0, 0.0)
        for index in stride(from: 0, to: min(on.count, off.count), by: 4) {
            func light(_ pixels: [Float]) -> Double {
                Double(
                    0.2126 * pixels[index] + 0.7152 * pixels[index + 1] + 0.0722
                        * pixels[index + 2])
            }
            let change = light(on) - light(off)
            squares += change * change
            total += light(off)
        }
        let count = Double(on.count / 4)
        return total > 0 ? (squares / count).squareRoot() / (total / count) : 0
    }

    /// A run's own motion at `places` from `before`, the frame before the event: its rms move
    /// and the share of it an affine map explains; the flock's rms radius about its centroid and
    /// its particles' distances from it at the quarter, the half and nine tenths, in radii; and
    /// the share of `pixels` (RGBA) darker than a tenth of the frame's 99th percentile's light.
    /// A body that swells as one sheet grows its three distances alike.
    static func ownMotion(_ places: [SIMD3<Float>], from before: [SIMD3<Float>], pixels: [Float])
        -> [CVarArg]
    {
        let figure = rigidity(zip(places, before).map { $0 - $1 }, at: before)
        let centroid = places.reduce(SIMD3<Float>.zero, +) / Float(places.count)
        let distances = places.map { simd_length($0 - centroid) / FlockSpace.sphereRadius }.sorted()
        let radius = (distances.reduce(0.0) { $0 + Double($1 * $1) } / Double(distances.count))
            .squareRoot()
        func quantile(_ q: Double) -> Float { distances[Int(Double(distances.count - 1) * q)] }
        // Every fourth pixel.
        let lights = stride(from: 0, to: pixels.count, by: 16).map {
            0.2126 * pixels[$0] + 0.7152 * pixels[$0 + 1] + 0.0722 * pixels[$0 + 2]
        }
        let top = lights.sorted()[lights.count * 99 / 100]
        let dark = Double(lights.filter { $0 < 0.1 * top }.count) / Double(lights.count)
        return [
            figure.rms, figure.affine, radius, quantile(0.25), quantile(0.5), quantile(0.9), dark,
        ]
    }

    /// The size of `moves` in radii, and the shares of their summed squares that the mean move
    /// and the best affine map of `places` explain, by least squares.
    static func rigidity(_ moves: [SIMD3<Float>], at places: [SIMD3<Float>]) -> (
        rms: Double, translation: Double, affine: Double
    ) {
        let count = Double(moves.count)
        var total = 0.0
        var mean = SIMD3<Double>.zero
        // The normal equations: XᵀX over [x y z 1], and XᵀD for each of the move's axes.
        var gram = [[Double]](repeating: [Double](repeating: 0, count: 4), count: 4)
        var cross = [[Double]](repeating: [Double](repeating: 0, count: 3), count: 4)
        for (move, place) in zip(moves, places) {
            let d = SIMD3<Double>(move)
            let x = [Double(place.x), Double(place.y), Double(place.z), 1]
            total += simd_length_squared(d)
            mean += d
            for row in 0..<4 {
                for column in 0..<4 { gram[row][column] += x[row] * x[column] }
                for axis in 0..<3 { cross[row][axis] += x[row] * d[axis] }
            }
        }
        mean /= count
        let coefficients = solve(gram, cross)
        var residual = 0.0
        for (move, place) in zip(moves, places) {
            let x = [Double(place.x), Double(place.y), Double(place.z), 1]
            for axis in 0..<3 {
                let fit = (0..<4).reduce(0.0) { $0 + x[$1] * coefficients[$1][axis] }
                let off = Double(move[axis]) - fit
                residual += off * off
            }
        }
        let radius = Double(FlockSpace.sphereRadius)
        guard total > 0 else { return (0, 0, 0) }
        return (
            (total / count).squareRoot() / radius, count * simd_length_squared(mean) / total,
            1 - residual / total
        )
    }

    /// `a` ⋅ result = `b`, by Gaussian elimination with partial pivoting.
    private static func solve(_ a: [[Double]], _ b: [[Double]]) -> [[Double]] {
        var a = a
        var b = b
        let n = a.count
        for column in 0..<n {
            let pivot = (column..<n).max { abs(a[$0][column]) < abs(a[$1][column]) }!
            a.swapAt(column, pivot)
            b.swapAt(column, pivot)
            for row in 0..<n where row != column {
                let factor = a[row][column] / a[column][column]
                for k in column..<n { a[row][k] -= factor * a[column][k] }
                for k in 0..<b[row].count { b[row][k] -= factor * b[column][k] }
            }
        }
        return (0..<n).map { row in b[row].map { $0 / a[row][row] } }
    }
}
