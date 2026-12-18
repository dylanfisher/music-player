import CoreGraphics
import Foundation
import ImageIO
import Metal

@testable import Analysis
@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// One of the owner's snapshots rendered as the owner saw it (ADR 0406): its track from the
/// corpus at 120 frames a second to its second, from the cast's seed, the map withheld unless
/// the cast had it, the look on screen pinned, at the snapshot's frame size and the count the
/// app draws, and the camera held at the snapshot's pose from the frames drawn before the still
/// (ADR 0408), unless the render leaves the director to place it. Writes the still as the app
/// writes a snapshot's frame (8-bit Display P3), its strip, the owner's frame and the still
/// side by side, and the picture's figures of both, each read from its PNG the same way, with
/// the eye's distance and how far outside the flock it stood in each.
enum SnapshotRender {
    static let framesPerSecond = 120.0

    /// What a render changes from the moment as the snapshot gives it, to find what makes the
    /// owner's flock differ from the render's (ADR 0410).
    struct Held {
        /// Directed values held at the snapshot's (`SnapshotForce`) over the `forceSeconds`
        /// before the still.
        var force: [String] = []
        var forceSeconds = 10.0
        /// A track the flock and the director run for `leadSeconds` from its start before the
        /// snapshot's track starts, as in the app when one track follows another; the
        /// snapshot's own track starts over.
        var lead: CorpusRun.Loaded?
        var leadSeconds = 0.0
        /// The frames a second the flock steps at.
        var framesPerSecond = SnapshotRender.framesPerSecond
        /// The screen's headroom the frame is drawn at, in place of the snapshot's or 1.
        var headroom: Float?
        /// How many times thinner the density field's sample is, in place of the snapshot's
        /// or 1 (`FeatureScale`).
        var splatThinning: Int?
        /// A pause of the song at `pauseAt` seconds into the track for `pauseSeconds`, as when
        /// the owner wrote the last snapshot's note: the flock steps on, hearing silence, and
        /// the song's position holds.
        var pauseAt = 0.0
        var pauseSeconds = 0.0
        /// A second into the track a whole burst is fired at, as the burst that brought the
        /// owner's look in.
        var burstAt: Double?
        /// Directed values set, by `SnapshotForce`'s names, from `setAt` seconds into the run
        /// to the still, so a render can take one force away at a time (ADR 0433).
        var set: [(name: String, value: Float)] = []
        var setAt = 0.0
        /// A swimmers draw the director is held to from the first frame (ADR 0433).
        var swimmers: Swimmers.Draw?
        /// A second into the track a shoot-off of size 1 starts at, in the places the draw's
        /// share picks.
        var shootAt: Double?

        /// What it changes, for the table: "-" for nothing.
        var label: String {
            var parts: [String] = []
            if !force.isEmpty {
                parts.append("force \(force.joined(separator: ",")) \(Int(forceSeconds))s")
            }
            if let lead { parts.append("lead \(lead.identity.title) \(Int(leadSeconds))s") }
            if framesPerSecond != SnapshotRender.framesPerSecond {
                parts.append("\(Int(framesPerSecond))fps")
            }
            if let headroom { parts.append("headroom \(headroom)") }
            if let splatThinning { parts.append("thinning \(splatThinning)") }
            if let burstAt { parts.append("burst at \(burstAt)s") }
            if !set.isEmpty {
                parts.append(
                    "set " + set.map { "\($0.name)=\($0.value)" }.joined(separator: ",")
                        + " from \(Int(setAt))s")
            }
            if let swimmers { parts.append("swimmers \(swimmers.share)") }
            if pauseSeconds > 0 {
                parts.append("paused \(Int(pauseSeconds))s at \(Int(pauseAt))s")
            }
            return parts.isEmpty ? "-" : parts.joined(separator: "; ")
        }
    }
    /// The width each picture takes in the pair.
    static let pairWidth = 960

    /// A frame's picture figures, read from its PNG at the descriptors' size.
    struct Figures {
        /// The lit edge p99 (ADR 0400).
        var sharpness: Double
        var lit: Double
        var fog: Double
    }

    struct Result {
        var particles: Int
        /// Whether the camera was held at the snapshot's pose.
        var posed: Bool
        var held: String
        /// The look the render drew at the still, as a timeline labels it.
        var look: String
        var owner: Figures
        var render: Figures
        /// The eye's distance from the flock's center and the share the look kept the camera
        /// outside the flock, at the still.
        var eye: Float
        var outside: Float
        var renderSeconds: Double
        /// The director's values and the flock's measures at the owner's frame beside the
        /// render's at its still (ADR 0410).
        var differences: [DirectedDifference]
        /// The head-and-tail cells at the still (ADR 0433).
        var cells = SwimmerCells.Measure()
    }

    /// Runs the flock and the director over `lead`'s first `seconds`, undrawn, then starts the
    /// snapshot's track as the app does when one track follows another: the flock, the
    /// ambience's clock and what else the director keeps across tracks carry over.
    static func lead(
        _ render: CorpusRender, with lead: CorpusRun.Loaded, seconds: Double,
        moment: SnapshotMoment, loaded: CorpusRun.Loaded, framesPerSecond: Double
    ) throws {
        let same = lead.identity == loaded.identity
        if !same { render.renderer.follow(track: lead.identity, seed: moment.seed ^ 0x0410) }
        let features = CorpusRender.heard(lead.cache, framesPerSecond: framesPerSecond)
        _ = try render.run(
            features: Array(features.prefix(Int(seconds * framesPerSecond))),
            framesPerSecond: framesPerSecond, draws: { _ in false })
        if same {
            render.renderer.restartTrack()
        } else {
            render.renderer.follow(track: loaded.identity, seed: moment.seed)
            if moment.mapGiven { render.renderer.useMap(loaded.cache.map) }
        }
    }

    /// The pose `pose` records, as the rig makes one, its matrix at `aspect`.
    static func pinned(_ pose: SnapshotMoment.Pose, aspect: Float) -> CameraRig.Pose {
        var camera = FlockCamera(orientation: pose.orientation, distance: pose.distance)
        (camera.target, camera.roll) = (pose.target, pose.roll)
        return CameraRig.Pose(
            camera: camera, fieldOfView: pose.fieldOfView, aim: pose.aim, outside: pose.outside,
            framedDistance: pose.framedDistance, floored: pose.floored, depth: pose.depth,
            cut: false,
            viewProjection: camera.viewProjection(fieldOfView: pose.fieldOfView, aspect: aspect))
    }

    /// `posed`: the camera held at the snapshot's pose; without it, where the director puts it.
    static func run(
        _ moment: SnapshotMoment, loaded: CorpusRun.Loaded, particles: Int, posed: Bool = true,
        held options: Held = Held(), title: String, folder: URL
    ) throws -> Result {
        let started = Date()
        let framesPerSecond = options.framesPerSecond
        let forced = try SnapshotForce.names(options.force)
        try SnapshotForce.check(forced, in: moment.directed)
        let manager = FileManager.default
        if manager.fileExists(atPath: folder.path) { try manager.removeItem(at: folder) }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: moment.seed,
            map: moment.mapGiven ? loaded.cache.map : nil, width: moment.width,
            height: moment.height, tuning: moment.tuning,
            memoryLog: folder.appendingPathComponent("memory.tsv", isDirectory: false))
        render.renderer.splatThinning = options.splatThinning ?? moment.drawn?.splatThinning ?? 1
        let headroom = options.headroom ?? moment.drawn?.headroom ?? 1
        render.headroom = headroom
        render.hdrHeadroom = 1
        // The still's second in the run, past a pause.
        let at = moment.seconds + options.pauseSeconds
        let still = CorpusSheets.Planned(
            FlaggedMoment(
                seconds: at, kind: .window, label: moment.folder.lastPathComponent,
                look: "-", section: "-", leads: "-"),
            seconds: at, framesPerSecond: framesPerSecond)
        var features = CorpusRender.heard(loaded.cache, framesPerSecond: framesPerSecond)
        let pauseFrom = Int(options.pauseAt * framesPerSecond)
        let paused = Int(options.pauseSeconds * framesPerSecond)
        if paused > 0 {
            features.insert(
                contentsOf: repeatElement(
                    LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true),
                    count: paused), at: min(pauseFrom, features.count))
        }
        let held = Set(still.spaced + still.consecutive)
        if let lead = options.lead {
            try Self.lead(
                render, with: lead, seconds: options.leadSeconds, moment: moment,
                loaded: loaded, framesPerSecond: framesPerSecond)
        }
        let forceFrom = still.still - Int(options.forceSeconds * framesPerSecond)
        let pose = pinned(moment.pose, aspect: Float(moment.width) / Float(moment.height))
        var grids: [Int: LightGrid] = [:]
        var thumbs: [Int: CGImage] = [:]
        var look = "-"
        var stillPose: CameraRig.Pose?
        var stillFields: SnapshotFields?
        var cells = SwimmerCells.Measure()
        let setters = SnapshotForce.paths
        for (name, _) in options.set where setters[name] == nil {
            throw CorpusError.badSnapshot("can't set \(name)")
        }
        let setFrom = Int(options.setAt * framesPerSecond)
        let stillURL = folder.appendingPathComponent("still.png", isDirectory: false)
        _ = try render.run(
            features: features, framesPerSecond: framesPerSecond, last: still.drawn.upperBound,
            position: { frame in
                Double(frame <= pauseFrom ? frame : max(frame - paused, pauseFrom))
                    / framesPerSecond
            },
            draws: { still.drawn.contains($0) }, holds: { held.contains($0) },
            hdr: { headroom != 1 && held.contains($0) },
            onGrid: { grids[$0.frame] = $0.grid },
            onHeld: { frame, _ in
                var pixels =
                    try headroom != 1
                    ? render.renderer.pixels(of: render.hdrTarget!) : render.pixels()
                thumbs[frame] = try StillImage.scaled(
                    StillImage.image(
                        pixels, width: render.target.width, height: render.target.height),
                    longEdge: ContactSheet.stripThumbWidth)
                guard frame == still.still else { return }
                stillPose = render.renderer.pose
                let positions = try render.renderer.readPositions()
                let velocities = try render.renderer.readVelocities()
                cells = SwimmerCells.measure(positions: positions, velocities: velocities)
                if let swim = render.renderer.lastStep?.swim, swim.x > 0 {
                    let released = SwimmerCells.measure(
                        positions: positions, velocities: velocities,
                        counted: { Swimmers.released(UInt32($0), share: swim.x) })
                    print("visualizer corpus snapshot swimmers \(swim): \(released.line)")
                    if let viewProjection = stillPose?.viewProjection,
                        let step = render.renderer.lastStep
                    {
                        let placed = SwimmerPlacement.measure(
                            positions: positions, velocities: velocities, share: swim.x,
                            settle: step.steer.z, top: SwimmerShaders.topShare * step.softSpeed.z,
                            viewProjection: viewProjection)
                        print("visualizer corpus snapshot swimmers placed: \(placed.line)")
                    }
                }
                stillFields = renderedFields(render.renderer, framesPerSecond: framesPerSecond)
                if let direction = render.renderer.direction {
                    look = TimelineRecorder.label(render.renderer.director.trace(direction))
                }
                let image = try FlockRenderer.image(
                    &pixels, width: render.target.width, height: render.target.height)
                try FrameCapture.png(image).write(to: stillURL)
            },
            onStep: { frame, _ in
                // Held from the frames drawn before the still, so the trails and the scene's
                // average are built from the owner's framing; before them the director's own
                // camera hears its counts.
                if posed, frame + 1 >= still.drawn.lowerBound { render.renderer.pinnedPose = pose }
                if let burstAt = options.burstAt,
                    frame + 1 == Int(burstAt * framesPerSecond)
                        + (burstAt > options.pauseAt ? paused : 0)
                {
                    render.renderer.fire(.burst)
                }
                if frame == 1, let swimmers = options.swimmers {
                    render.renderer.director.heardSnare.swimmers.pinned = swimmers
                }
                if let shootAt = options.shootAt, let swimmers = options.swimmers,
                    frame + 1 == Int(shootAt * framesPerSecond)
                {
                    render.renderer.swimShoot.start(size: 1, share: swimmers.shootShare)
                }
                if !options.set.isEmpty, frame + 1 == setFrom {
                    let set = options.set
                    render.renderer.directing = { direction in
                        for (name, value) in set { setters[name]?(&direction, value) }
                    }
                }
                if !forced.isEmpty, frame + 1 == forceFrom {
                    render.renderer.directing = { direction in
                        SnapshotForce.apply(forced, from: moment.directed, to: &direction)
                    }
                }
            })
        var planned = still
        planned.moment.look = look
        try manager.createDirectory(
            at: folder.appendingPathComponent("strips", isDirectory: true),
            withIntermediateDirectories: true)
        try CorpusSheets.writeStrip(
            planned, name: "strip", thumbs: thumbs, grids: grids,
            flicker: CorpusSheets.flicker(
                planned, grids: grids, framesPerSecond: framesPerSecond),
            title: title, framesPerSecond: framesPerSecond, folder: folder)
        // `writeStrip` writes into `strips/`; the one strip sits beside the still.
        try manager.moveItem(
            at: folder.appendingPathComponent("strips/strip.png", isDirectory: false),
            to: folder.appendingPathComponent("strip.png", isDirectory: false))
        try manager.removeItem(at: folder.appendingPathComponent("strips", isDirectory: true))
        let ownerURL = moment.folder.appendingPathComponent(
            SnapshotMoment.pngName, isDirectory: false)
        let owner = try figures(png: ownerURL, grid: render.frameGrid)
        let drawn = try figures(png: stillURL, grid: render.frameGrid)
        try writePair(
            owner: ownerURL, render: stillURL, figures: (owner, drawn),
            to: folder.appendingPathComponent("pair.png", isDirectory: false))
        guard let shown = stillPose, let stillFields else {
            throw CorpusError.badRender("no pose at the still")
        }
        let differences = DirectedDifference.rows(
            snapshot: moment.directed.merging(moment.measured) { first, _ in first },
            render: stillFields)
        let result = Result(
            particles: particles, posed: posed, held: options.label, look: look, owner: owner,
            render: drawn,
            eye: shown.depth, outside: shown.outside,
            renderSeconds: Date().timeIntervalSince(started), differences: differences,
            cells: cells)
        print("visualizer corpus snapshot \(moment.folder.lastPathComponent) cells: \(cells.line)")
        try (header + "\n" + line(moment, result) + "\n").write(
            to: folder.appendingPathComponent("figures.tsv", isDirectory: false),
            atomically: true, encoding: .utf8)
        try ([DirectedDifference.header] + differences.map(\.line)).joined(separator: "\n")
            .appending("\n").write(
                to: folder.appendingPathComponent("directed.tsv", isDirectory: false),
                atomically: true, encoding: .utf8)
        return result
    }

    /// What the render's director directed at the still and what its flock measured, by the
    /// names a snapshot records them under; its frames are paced at `framesPerSecond`, none
    /// dropped.
    static func renderedFields(_ renderer: FlockRenderer, framesPerSecond: Double)
        -> SnapshotFields
    {
        var fields = renderer.direction.map { SnapshotValue.fields(of: $0, named: "") } ?? [:]
        let step = 1 / framesPerSecond
        let pacing = VisualizerSnapshot.Pacing(
            step: Float(step), nominal: step, averageSeconds: step, worstSeconds: step,
            frames: Int(FrameStats.windowSeconds * framesPerSecond), dropped: 0)
        fields.merge(SnapshotMoment.measuredFields(renderer.snapshotMeasured, pacing)) {
            first, _ in first
        }
        return fields
    }

    static let header =
        "snapshot\ttrack\tseconds\tparticles\tsize\tmap\tcamera\theld\tlook drawn\towner sharp"
        + "\trender sharp\towner lit\trender lit\towner fog\trender fog\towner eye\trender eye"
        + "\towner outside\trender outside\tdirected differ\trender s"

    static func line(_ moment: SnapshotMoment, _ result: Result) -> String {
        [
            moment.folder.lastPathComponent, moment.trackID, String(format: "%.2f", moment.seconds),
            "\(result.particles)", "\(moment.width)x\(moment.height)",
            moment.mapGiven ? "given" : "withheld", result.posed ? "posed" : "free", result.held,
            result.look,
            String(format: "%.3f", result.owner.sharpness),
            String(format: "%.3f", result.render.sharpness),
            String(format: "%.3f", result.owner.lit), String(format: "%.3f", result.render.lit),
            String(format: "%.3f", result.owner.fog), String(format: "%.3f", result.render.fog),
            String(format: "%.2f", moment.pose.depth), String(format: "%.2f", result.eye),
            String(format: "%.2f", moment.pose.outside), String(format: "%.2f", result.outside),
            "\(result.differences.filter { $0.differs && $0.snapshot != nil }.count)",
            String(format: "%.0f", result.renderSeconds),
        ].joined(separator: "\t")
    }

    /// The figures of the PNG at `url`: decoded into extended linear Display P3, then read by
    /// `grid` on the GPU as a render's frame is, so the owner's frame and the render's still
    /// are read the same way.
    static func figures(png url: URL, grid: FrameGrid) throws -> Figures {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let space = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3)
        else { throw CorpusError.badImage("can't read \(url.path)") }
        let (width, height) = (image.width, image.height)
        var pixels = [Float](repeating: 0, count: width * height * 4)
        let drew = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 32,
                    bytesPerRow: width * 16, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                        | CGBitmapInfo.floatComponents.rawValue
                        | CGBitmapInfo.byteOrder32Little.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drew else { throw CorpusError.badImage("a \(width) by \(height) float frame") }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: width, height: height, mipmapped: false)
        descriptor.storageMode = .shared
        descriptor.usage = .shaderRead
        guard let texture = grid.device.makeTexture(descriptor: descriptor),
            let commands = grid.device.makeCommandQueue()?.makeCommandBuffer()
        else { throw CorpusError.badRender("no texture for \(url.lastPathComponent)") }
        texture.replace(
            region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: pixels,
            bytesPerRow: width * 16)
        let cells = try grid.makeGridBuffer()
        let reduced = try grid.makeImageBuffer()
        grid.encodeGrid(of: texture, into: cells, on: commands)
        grid.encodeImage(of: texture, into: reduced, on: commands)
        commands.commit()
        commands.waitUntilCompleted()
        let small = grid.pixels(reduced)
        return Figures(
            sharpness: PictureDescriptors(
                pixels: small, width: grid.imageWidth, height: grid.imageHeight
            ).sharpness,
            lit: Double(grid.cells(cells).lit),
            fog: Fog.of(pixels: small, width: grid.imageWidth, height: grid.imageHeight))
    }

    /// The owner's frame on the left and the render's still on the right, each labelled with
    /// its figures.
    static func writePair(
        owner: URL, render: URL, figures: (owner: Figures, render: Figures), to url: URL
    ) throws {
        func image(_ url: URL) throws -> CGImage {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
            else { throw CorpusError.badImage("can't read \(url.path)") }
            return try StillImage.scaled(image, longEdge: pairWidth)
        }
        let left = try image(owner)
        let right = try image(render)
        let label = 24
        let context = try StillImage.context(
            width: left.width + right.width, height: max(left.height, right.height) + label)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: context.width, height: context.height))
        context.draw(left, in: CGRect(x: 0, y: 0, width: left.width, height: left.height))
        context.draw(
            right, in: CGRect(x: left.width, y: 0, width: right.width, height: right.height))
        func text(_ name: String, _ f: Figures) -> String {
            String(
                format: "%@  sharp %.3f  lit %.3f  fog %.3f", name, f.sharpness, f.lit, f.fog)
        }
        let y = CGFloat(context.height - label + 7)
        StillImage.label(text("owner's frame", figures.owner), in: context, x: 8, y: y)
        StillImage.label(
            text("render", figures.render), in: context, x: CGFloat(left.width + 8), y: y)
        guard let pair = context.makeImage() else { throw CorpusError.badImage("the pair") }
        try StillImage.writePNG(pair, to: url)
    }
}
