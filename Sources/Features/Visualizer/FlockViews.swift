import Analysis
import Choreography
import Metal
import simd

/// One simulation drawn on several displays (ADR 0533): the frame steps once, for the display
/// that drives it, and each other display draws the same flock at its own size and headroom.
extension FlockRenderer {
    /// How the driving display's frame is drawn while others show the flock too; with none, the
    /// defaults, which change nothing.
    struct Views {
        /// The part of the picture it shows while one picture spans the displays.
        var part: ViewPart?
        /// The highest headroom of the displays, which the white count reads the light at: one
        /// exposure and one highlight room serve them all.
        var mostHeadroom: Float?
    }

    /// Steps the flock by `dt` seconds, already clamped by the caller, and draws it into
    /// `target`, an `rgba16Float` texture, mapped to `headroom`, the brightest value the
    /// screen shows now (1 on an SDR screen).
    func encodeFrame(
        into target: MTLTexture, features: LiveFeatures, dt: Float, headroom: Float,
        on commands: MTLCommandBuffer
    ) {
        if let tone = encodeScene(
            width: target.width, height: target.height, features: features, dt: dt,
            headroom: headroom, on: commands)
        {
            encodeTone(tone, into: target, on: commands)
        }
    }

    /// All of a frame but its last pass, for a `width` by `height` target, and what that pass,
    /// `encodeTone`, reads; nil when the GPU couldn't hold the scene.
    func encodeScene(
        width: Int, height: Int, features: LiveFeatures, dt: Float, headroom: Float,
        on commands: MTLCommandBuffer
    ) -> Tone? {
        // The director and the camera see the whole picture where it spans. A drawable not yet
        // the part's size shows the whole, or the tiles' lists would be another size's.
        let part = views.part.flatMap { $0.fits(width: width, height: height) ? $0 : nil }
        let canvas = part.map { (Int($0.canvas.x), Int($0.canvas.y)) } ?? (width, height)
        drawnSize = canvas
        var uniforms = makeUniforms(
            features, dt: dt, headroom: headroom, width: canvas.0, height: canvas.1)
        encodeStep(&uniforms, on: commands)
        encodeCeiling(&uniforms, dt: dt)
        let stepped = uniforms
        if let part { uniforms = view(of: stepped, part, headroom: headroom) }
        return encodePicture(
            uniforms, stepped: stepped, width: width, height: height, dt: dt, counts: true,
            on: commands)
    }

    /// Draws the frame `tone` is of again into `target`, for another display that shows `part`
    /// at `headroom`, with its own `targets`; after the driving display's last pass, since the
    /// orbs are placed anew. With no target, a frame that display doesn't show, only its slow
    /// trails move on, or they would be left with gaps.
    func encodeView(
        of tone: Tone, _ part: ViewPart, headroom: Float, dt: Float, targets: ViewTargets,
        into target: MTLTexture?, on commands: MTLCommandBuffer
    ) {
        if pose?.cut == true || targets.particles != capacity {
            (targets.trailWeight, targets.slowTrailsClear) = (0, true)
            targets.particles = capacity
        }
        let second = secondTone
        secondTone = nil
        exchange(targets)
        defer {
            exchange(targets)
            secondTone = second
        }
        var uniforms = view(of: tone.stepped, part, headroom: headroom)
        guard let target, part.fits(width: target.width, height: target.height) else {
            if scene != nil { encodeSlowTrails(&uniforms, dt: dt, on: commands) }
            return
        }
        if let drawn = encodePicture(
            uniforms, stepped: tone.stepped, width: target.width, height: target.height, dt: dt,
            counts: false, on: commands)
        {
            encodeTone(drawn, into: target, on: commands)
        }
    }

    /// `stepped`, the uniforms the flock was stepped with, as a display that shows `part` at
    /// `headroom` draws with them; the orbs are placed on it.
    private func view(of stepped: FlockUniforms, _ part: ViewPart, headroom: Float)
        -> FlockUniforms
    {
        var made = stepped
        let scale = sceneScale(width: Int(part.size.x), height: Int(part.size.y))
        let (width, height) = (Float(drawnSize.width), Float(drawnSize.height))
        if let pose {
            // Another shape of frame shows more or less to the sides, at the same height.
            var projection = pose.viewProjection
            let wider = (width / height) / (part.canvas.x / part.canvas.y)
            for column in 0..<4 { projection[column].x *= wider }
            made.viewProjection = part.crop * Self.aimed(projection, at: pose.aim)
        }
        (made.view.x, made.view.y) = (part.size.x * scale, part.size.y * scale)
        // The light a particle gives follows the whole picture's pixels (ADR 0247).
        let pixels = part.canvas.x * part.canvas.y * scale * scale
        made.look.x *= pixels / (width * height * stepped.tone.z * stepped.tone.z)
        made.tone = Self.secondTone(
            stepped.tone, headroom: headroom, share: tuning.float(.knee))
        made.tone.z = scale
        project(made.viewProjection, width: part.size.x, height: part.size.y)
        return made
    }

    /// Puts `targets` in the place of the renderer's own, and them in `targets`.
    private func exchange(_ targets: ViewTargets) {
        swap(&scene, &targets.scene)
        swap(&trailWeight, &targets.trailWeight)
        swap(&slowTrails, &targets.slowTrails)
        // After the scene, whose width labels it.
        swap(&trailRaster, &targets.trailRaster)
        swap(&slowTrailsClear, &targets.slowTrailsClear)
        swap(&sinceTrail, &targets.sinceTrail)
        swap(&sinceScene, &targets.sinceScene)
        swap(&drewAccents, &targets.drewAccents)
        lineTiles?.exchange(&targets.lines)
        trailTiles?.exchange(&targets.trails)
    }
}

/// What the renderer keeps from frame to frame in a display's own pixels: its scene, its slow
/// trails and its tiles' figures. At 5120 by 2880 about 0.48 GB with the trails on.
final class ViewTargets {
    fileprivate var scene: MTLTexture?
    fileprivate var trailWeight: Float = 0
    fileprivate var slowTrails: MTLTexture?
    fileprivate var trailRaster: MTLBuffer?
    fileprivate var slowTrailsClear = true
    fileprivate var sinceTrail = Float.infinity
    fileprivate var sinceScene = 0
    fileprivate var drewAccents = false
    fileprivate var lines = LineTiles.Sized()
    fileprivate var trails = LineTiles.Sized()
    /// The particles the trails were drawn of.
    fileprivate var particles = 0
}
