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
        /// The look the render drew at the still, as a timeline labels it.
        var look: String
        var owner: Figures
        var render: Figures
        /// The eye's distance from the flock's center and the share the look kept the camera
        /// outside the flock, at the still.
        var eye: Float
        var outside: Float
        var renderSeconds: Double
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
        title: String, folder: URL
    ) throws -> Result {
        let started = Date()
        let manager = FileManager.default
        if manager.fileExists(atPath: folder.path) { try manager.removeItem(at: folder) }
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        let render = try CorpusRender(
            particles: particles, track: loaded.identity, seed: moment.seed,
            map: moment.mapGiven ? loaded.cache.map : nil, width: moment.width,
            height: moment.height, tuning: moment.tuning,
            memoryLog: folder.appendingPathComponent("memory.tsv", isDirectory: false))
        render.renderer.splatThinning = moment.drawn?.splatThinning ?? 1
        let headroom = moment.drawn?.headroom ?? 1
        render.headroom = headroom
        render.hdrHeadroom = 1
        let still = CorpusSheets.Planned(
            FlaggedMoment(
                seconds: moment.seconds, kind: .window, label: moment.folder.lastPathComponent,
                look: "-", section: "-", leads: "-"),
            seconds: moment.seconds, framesPerSecond: framesPerSecond)
        let held = Set(still.spaced + still.consecutive)
        let pose = pinned(moment.pose, aspect: Float(moment.width) / Float(moment.height))
        var grids: [Int: LightGrid] = [:]
        var thumbs: [Int: CGImage] = [:]
        var look = "-"
        var stillPose: CameraRig.Pose?
        let stillURL = folder.appendingPathComponent("still.png", isDirectory: false)
        _ = try render.run(
            features: CorpusRender.heard(loaded.cache, framesPerSecond: framesPerSecond),
            framesPerSecond: framesPerSecond, last: still.drawn.upperBound,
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
        guard let shown = stillPose else { throw CorpusError.badRender("no pose at the still") }
        let result = Result(
            particles: particles, posed: posed, look: look, owner: owner, render: drawn,
            eye: shown.depth, outside: shown.outside,
            renderSeconds: Date().timeIntervalSince(started))
        try (header + "\n" + line(moment, result) + "\n").write(
            to: folder.appendingPathComponent("figures.tsv", isDirectory: false),
            atomically: true, encoding: .utf8)
        return result
    }

    static let header =
        "snapshot\ttrack\tseconds\tparticles\tsize\tmap\tcamera\tlook drawn\towner sharp"
        + "\trender sharp\towner lit\trender lit\towner fog\trender fog\towner eye\trender eye"
        + "\towner outside\trender outside\trender s"

    static func line(_ moment: SnapshotMoment, _ result: Result) -> String {
        [
            moment.folder.lastPathComponent, moment.trackID, String(format: "%.2f", moment.seconds),
            "\(result.particles)", "\(moment.width)x\(moment.height)",
            moment.mapGiven ? "given" : "withheld", result.posed ? "posed" : "free", result.look,
            String(format: "%.3f", result.owner.sharpness),
            String(format: "%.3f", result.render.sharpness),
            String(format: "%.3f", result.owner.lit), String(format: "%.3f", result.render.lit),
            String(format: "%.3f", result.owner.fog), String(format: "%.3f", result.render.fog),
            String(format: "%.2f", moment.pose.depth), String(format: "%.2f", result.eye),
            String(format: "%.2f", moment.pose.outside), String(format: "%.2f", result.outside),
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
