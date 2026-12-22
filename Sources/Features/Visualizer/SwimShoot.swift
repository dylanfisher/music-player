import Choreography
import Metal

/// A shoot-off of the swimmers (ADR 0433, rule 17): on a kick or a snare the director lets
/// through, the swimmers in a share of places, a new share each time, are pushed along their
/// own velocities for `pushSeconds`, then glide back to their pace as the top speed's lift
/// fades over `glideSeconds`. Each particle goes along its own heading, so a cell darts on the
/// way it swims and the cells beside it go their own ways: no move of the whole flock. One
/// runs at a time.
struct SwimShoot {
    /// The speed a shoot-off of size 1 adds, in the flock's radii a second: about four times
    /// a swimmer's own speed.
    static let speed: Float = 0.4
    static let pushSeconds: Float = 0.1
    static let glideSeconds: Float = 0.4

    /// The running shoot-off's age in seconds, size and share of places.
    private var running: (age: Float, size: Float, share: Float)?
    /// The shoot-offs started, which picks each one's places.
    private var count: UInt32 = 0
    /// The snare's throw of the swimmers (ADR 0440).
    var thrown = SwimThrow()

    /// Starts a shoot-off of `size` in `share` of the places, unless one is running.
    mutating func start(size: Float, share: Float) {
        guard size > 0, share > 0, running == nil else { return }
        running = (0, min(size, 1), min(share, 0.999))
        count &+= 1
    }

    mutating func advance(dt: Float) {
        guard var shoot = running else { return }
        shoot.age += dt
        running = shoot.age > Self.pushSeconds + Self.glideSeconds ? nil : shoot
    }

    /// The steer pass's `swim` lane past its share: y the push along a shot particle's own way,
    /// in world units a second squared, while it pushes; z the shoot-off's number with its
    /// share of places as the fraction; w the speed it lifts the top by, fading over the
    /// glide. y, z and w 0 with none running.
    func lanes() -> SIMD3<Float> {
        guard let shoot = running else { return .zero }
        let gained = Self.speed * FlockSpace.sphereRadius * shoot.size
        let push = shoot.age < Self.pushSeconds ? gained / Self.pushSeconds : 0
        let x = min(max((shoot.age - Self.pushSeconds) / Self.glideSeconds, 0), 1)
        let lift = gained * (1 - x * x * (3 - 2 * x))
        return SIMD3(push, Float(count % 4096) + shoot.share, lift)
    }
}

extension FlockRenderer {
    /// The swimmers' lanes for the frame (ADR 0433): the share released and a shoot-off in
    /// `swim`, and in `swimFlock` the separation, settling density, flow scale and flow speed
    /// of a whole spread, the paused flock's. All 0 with no swimmers, which the steer pass
    /// skips.
    func encodeSwimmers(
        _ uniforms: inout FlockUniforms, t: DirectedTuning, ambience: Ambience.Frame, dt: Float
    ) {
        let swimmers = direction?.swimmers ?? .none
        swimShoot.advance(dt: dt)
        swimShoot.start(size: swimmers.shoot, share: swimmers.shootShare)
        swimShoot.thrown.advance(dt: dt)
        if swimmers.snare != .body, let snare = direction?.snareTwist, snare != 0 {
            swimShoot.thrown.start(size: abs(snare) * swimmers.feel)
        }
        guard swimmers.share > 0 else { return }
        if swimmers.feel > 0 {
            let thrown = swimShoot.thrown.lanes(dt: dt)
            uniforms.swimFeel = SIMD4(min(swimmers.feel, 1), thrown.x, thrown.y, thrown.z)
        }
        uniforms.swimJoin = SIMD4(min(swimmers.join, 1), swimmers.shapeSeed, 0, 0)
        uniforms.swimMusic = SIMD4(min(swimmers.music, 1), min(swimmers.musicDrums, 1), 0, 0)
        // The snare's throw of the swimmers alone leaves the body be.
        if swimmers.snare == .swimmers {
            (uniforms.snare, uniforms.snareWay, uniforms.snareAxis) = (.zero, .zero, .zero)
        }
        let shoot = swimShoot.lanes()
        uniforms.swim = SIMD4(min(swimmers.share, 1), shoot.x, shoot.y, shoot.z)
        uniforms.swimFlock = SIMD4(
            t.float(.separation) * t.float(.spreadSeparation) * ambience.separation,
            t.float(.spreadDensity) * ambience.settle,
            t.float(.flowScale) * t.float(.spreadFlowScale),
            t.float(.flowSpeed) * t.float(.spreadFlowSpeed) * (direction?.flow ?? 1))
    }
}

extension FlockRenderer {
    /// The swimmers' step on the steer's encoder, its buffers and textures bound, when any
    /// are out.
    func encodeSwimmerStep(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard steering.swim.x > 0 else { return }
        encoder.setComputePipelineState(pipelines.swimPipeline)
        dispatch(
            encoder, pipelines.swimPipeline,
            threads: PackedFlock.threads(share: steering.swim.x, of: Int(steering.grid.w)))
    }

    /// The rings' stack opened (`RingSpread`) on the steer's encoder, its buffers bound, when
    /// the pass runs.
    func encodeRingSpread(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard RingSpread.runs(steering) else { return }
        encoder.setComputePipelineState(pipelines.ringSpreadPipeline)
        dispatch(encoder, pipelines.ringSpreadPipeline)
    }

    /// The rings' and the lattice's variety (`FormVariety`) on the steer's encoder, its
    /// buffers bound, when the pass runs.
    func encodeFormVariety(_ encoder: MTLComputeCommandEncoder, _ steering: FlockUniforms) {
        guard formVariety.runs(steering) else { return }
        let packed = formVariety.packed()
        packed.withUnsafeBytes {
            encoder.setBytes(
                $0.baseAddress!, length: $0.count, index: FormVariety.uniformsIndex)
        }
        encoder.setComputePipelineState(pipelines.formVarietyPipeline)
        dispatch(encoder, pipelines.formVarietyPipeline)
    }
}
