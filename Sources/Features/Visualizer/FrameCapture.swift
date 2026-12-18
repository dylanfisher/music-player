import Choreography
import CoreGraphics
import Foundation
import ImageIO
import Metal
import UniformTypeIdentifiers

/// A frame kept for a snapshot (ADR 0377): the frame drawn to the screen, toned again for
/// SDR into a target of its own by the same tone pass, as a clip's second picture is
/// (`FlockRenderer.secondTone`), so the frame on screen is drawn as it would have been; and
/// what the director, the camera and the reading were at it.
struct FrameCapture: Sendable {
    /// Hears the capture, or why there's none, on any thread.
    typealias Done = @Sendable (Result<FrameCapture, any Error>) -> Void

    /// The frame as an 8-bit Display P3 PNG.
    var png: Data
    var frame: VisualizerSnapshot.Frame
    /// The look auditioned on screen, nil while the audition is off (ADR 0447), and the middle
    /// on screen, nil but between two slots (ADR 0448), and the bred look's parents, nil but
    /// for a child of H.
    var genes: LookGenes?
    var middle: LookKeep.Middle?
    var bred: LookKeep.Bred?
    /// The values the frame was drawn with while the audition was on or easing back, which
    /// differ from the panel's; nil while it's off.
    var tuning: TuningValues?
}

extension FlockRenderer {
    /// What a snapshot records of the frame just encoded, drawn into a `width` by `height`
    /// drawable at `headroom`.
    func snapshotFrame(width: Int, height: Int, headroom: Float) -> VisualizerSnapshot.Frame {
        var camera = SnapshotValue.fields(of: pose as Any, named: "pose")
        camera.merge(SnapshotValue.fields(of: rig, named: "rig")) { first, _ in first }
        let drawn = VisualizerSnapshot.Drawn(
            particles: particleCount, width: width, height: height, headroom: headroom,
            splatThinning: splatThinning)
        guard let direction else {
            return VisualizerSnapshot.Frame(
                look: nil, directed: nil, camera: camera, reading: nil, drawn: drawn,
                measured: snapshotMeasured)
        }
        camera.merge(director.snapshotCamera) { first, _ in first }
        return VisualizerSnapshot.Frame(
            look: director.snapshotLook, directed: SnapshotValue.fields(of: direction, named: ""),
            camera: camera, reading: director.snapshotReading(direction), drawn: drawn,
            measured: snapshotMeasured)
    }

    /// What a snapshot records of the flock as the frames last measured it (ADR 0410).
    var snapshotMeasured: VisualizerSnapshot.Measured {
        VisualizerSnapshot.Measured(
            occupancy: occupancy, lit: litShare, contrast: contrast, reach: flockReach,
            fog: measuredFog, occupancyLight: occupancyLight, scatter: events.scatter,
            floor: SnapshotValue.fields(of: cameraFloor, named: ""), flockSeconds: seconds,
            trackSeconds: director.trackSeconds)
    }

    /// The steer kernel the last step stepped with, as `FlockPipelines.steer(for:)` picks it:
    /// the one its uniforms want, or the rebuilt forms' in place of a pinned one not ready, or
    /// the plain one while it compiles; "no step yet" before the first.
    var snapshotSteerKernel: String {
        guard let u = lastStep else { return "no step yet" }
        let wanted = SteerKernel.kernel(
            kinds: u.shapeKinds, weights: SIMD2(u.shapeWeights.x, u.shapeWeights.y),
            field: u.organicA.x > 0, mingle: u.mingle.y > 0)
        let ready = pipelines.steers.ready
        let fallback = SteerKernel(wanted.variant, mingle: wanted.mingle)
        let used = [wanted, fallback].first(where: ready.contains) ?? SteerKernel(.plain)
        return [
            "\(used.variant)", used.mingle ? "with a mingle" : nil, used.pinned.map { "\($0)" },
        ].compactMap { $0 }.joined(separator: " ")
    }

    /// `pixels`, RGBA floats in extended linear Display P3, rows from the top, as an image.
    static func image(_ pixels: inout [Float], width: Int, height: Int) throws -> CGImage {
        try pixels.withUnsafeMutableBytes { bytes -> CGImage in
            guard
                let space = CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3),
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 32,
                    bytesPerRow: width * 16, space: space,
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                        | CGBitmapInfo.floatComponents.rawValue
                        | CGBitmapInfo.byteOrder32Little.rawValue),
                let made = context.makeImage()
            else { throw VisualizerError(description: "Couldn't make an image of the frame.") }
            return made
        }
    }
}

extension FrameCapture {
    /// The capture of a frame whose second tone, `width` by `height` halves, the GPU copied
    /// into `halves`.
    init(
        halves: MTLBuffer, width: Int, height: Int, frame: VisualizerSnapshot.Frame,
        genes: LookGenes?, middle: LookKeep.Middle?, bred: LookKeep.Bred?,
        tuning: TuningValues?
    ) throws {
        var pixels = try FlockRenderer.widen(halves, count: width * height * 4)
        let image = try FlockRenderer.image(&pixels, width: width, height: height)
        png = try Self.png(image)
        self.frame = frame
        self.genes = genes
        self.middle = middle
        self.bred = bred
        self.tuning = tuning
    }

    /// `image` drawn into 8-bit Display P3, which clips what is past SDR white, as a PNG.
    static func png(_ image: CGImage) throws -> Data {
        guard let space = CGColorSpace(name: CGColorSpace.displayP3),
            let context = CGContext(
                data: nil, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: 0, space: space,
                bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw VisualizerError(description: "Couldn't make the frame's PNG.") }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        let data = NSMutableData()
        guard let narrowed = context.makeImage(),
            let destination = CGImageDestinationCreateWithData(
                data, UTType.png.identifier as CFString, 1, nil)
        else { throw VisualizerError(description: "Couldn't make the frame's PNG.") }
        CGImageDestinationAddImage(destination, narrowed, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw VisualizerError(description: "Couldn't write the frame's PNG.")
        }
        return data as Data
    }
}

extension FlockFrames {
    /// Before a frame drawn into `drawable` while a capture waits: a target of its size,
    /// which the frame's second tone draws into at SDR, or the captures failed and dropped.
    func startCapture(width: Int, height: Int) -> MTLTexture? {
        guard !captures.isEmpty else { return nil }
        do {
            let target = try renderer.makeTarget(width: width, height: height)
            renderer.secondTone = (target, 1)
            return target
        } catch {
            failCaptures(error)
            return nil
        }
    }

    /// After the frame is encoded on `commands` at `headroom`: copies `target` for the
    /// captures waiting, and hands them the frame, with how the frames before it ran,
    /// `pacing`, and what the frames and the Mac were doing, `conditions`, once the GPU is
    /// done, its PNG made off the frames' thread.
    func finishCapture(
        _ target: MTLTexture, headroom: Float, pacing: VisualizerSnapshot.Pacing,
        conditions: VisualizerSnapshot.Conditions, on commands: MTLCommandBuffer
    ) {
        renderer.secondTone = nil
        let waiting = captures
        captures = []
        let (width, height) = (target.width, target.height)
        let rowBytes = width * 4 * MemoryLayout<UInt16>.size
        guard
            let halves = renderer.device.makeBuffer(
                length: rowBytes * height, options: .storageModeShared),
            let blit = commands.makeBlitCommandEncoder()
        else {
            let problem = VisualizerError(description: "The GPU couldn't copy the frame.")
            for done in waiting { done(.failure(problem)) }
            return
        }
        blit.copy(
            from: target, sourceSlice: 0, sourceLevel: 0,
            sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: width, height: height, depth: 1),
            to: halves, destinationOffset: 0, destinationBytesPerRow: rowBytes,
            destinationBytesPerImage: rowBytes * height)
        blit.endEncoding()
        var drawn = renderer.snapshotFrame(width: width, height: height, headroom: headroom)
        drawn.pacing = pacing
        drawn.conditions = conditions
        let frame = drawn
        let (genes, middle, bred) = (audition.onScreen, audition.keptMiddle, audition.keptBred)
        let tuning = audition.isActive ? renderer.tuning : nil
        let copy = CopiedFrame(halves: halves)
        commands.addCompletedHandler { done in
            let failed = done.error.map { "\($0)" }
            DispatchQueue.global(qos: .userInitiated).async {
                let result = Result {
                    if let failed {
                        throw VisualizerError(
                            description: "The GPU didn't draw the frame: \(failed)")
                    }
                    return try FrameCapture(
                        halves: copy.halves, width: width, height: height, frame: frame,
                        genes: genes, middle: middle, bred: bred, tuning: tuning)
                }
                for done in waiting { done(result) }
            }
        }
    }

    /// Tells every capture waiting why there's none.
    func failCaptures(_ error: any Error) {
        let waiting = captures
        captures = []
        for done in waiting { done(.failure(error)) }
    }
}

/// The buffer a frame's copy lands in, handed from the frames' thread to the one that reads
/// it. Unchecked Sendable: a serial order keeps it safe, the GPU writing it before the
/// command buffer's completed handler reads it, and nothing else holds it.
private struct CopiedFrame: @unchecked Sendable {
    var halves: MTLBuffer
}
