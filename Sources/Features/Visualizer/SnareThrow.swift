import Choreography
import Foundation

/// The snare's crack as `FlockUniforms.snare`, `snareWay` and `snareAxis` hold it (ADR 0370,
/// rule 17): the flock's particles are thrown sideways along the camera's right, each its own
/// distance and way, and the flock's own forces and its top speed take them back in. A
/// particle's strength comes from its own number and from where it lies in a band of the body
/// new to each snare, so some fly far, many a little and some not at all: the body is never
/// moved as one sheet, as a shear or a shift of the whole would move it. One push, no ringing.
/// Each throw's way in the camera's plane and its spread are the director's (ADR 0430): along
/// the camera's right, each snare the other way, unless the look's spray turns it. One runs at
/// a time.
struct SnareThrow {
    /// The speed a particle of strength 1 is thrown at, at size 1 and Snare Twist Push 1, in
    /// radii a second.
    static let speed: Float = 4
    /// The seconds the push acts over: it gives the whole speed in its first 40 ms, so the
    /// throw shows at the snare.
    static let push: Float = 0.04
    /// The seconds the speed it gave may pass the top speed over, falling by e, so the top
    /// speed brings a thrown particle in, not a push back.
    static let coast: Float = 0.12
    /// How long a throw runs: by then its allowance is under 3% of its most.
    static let seconds: Float = 0.45
    /// The light on a thrown particle of strength 1 at the push's end, at size 1.
    static let light: Float = 6

    /// The running throw's age in seconds, its size signed by its way, its way in the
    /// camera's right and up, its spread, 0 to 1, and the part of the body it takes.
    private var running:
        (age: Float, size: Float, way: SIMD2<Float>, spread: Float, part: SnareParts.Part)?
    /// The throws started, which picks each one's band and strengths.
    private var count: UInt32 = 0

    /// Starts a throw of `size`, signed by its way, unless one is running: replacing it would
    /// end its push in a frame (rule 4). `way` is a unit, x along the camera's right and y its
    /// up, which the sign turns; `spread`, 0 to 1, from a spray along it to one every way
    /// (`Direction.snareWay`, `SnareSpray.Draw.spread`); `part`, the part of the body it takes,
    /// held for the throw (`Direction.snarePart`, ADR 0442).
    mutating func start(
        size: Float, way: SIMD2<Float> = SIMD2(1, 0), spread: Float = 0,
        part: SnareParts.Part = .whole
    ) {
        guard size != 0, running == nil else { return }
        running = (0, min(max(size, -1), 1), way, min(max(spread, 0), 1), part)
        count &+= 1
    }

    /// The running throw's part as `FlockUniforms.snarePart` holds it (`SnarePartMask.lane`),
    /// 0 for the whole body or no throw.
    var partLane: SIMD4<Float> { running.map { SnarePartMask.lane($0.part) } ?? .zero }

    /// Ages the throw by `dt`, ending it once its allowance has run out.
    mutating func advance(dt: Float) {
        guard var thrown = running else { return }
        thrown.age += dt
        running = thrown.age > Self.seconds ? nil : thrown
    }

    /// The share of its speed the push has given by `t` seconds: 0 to 1, smooth at both ends.
    static func given(_ t: Float) -> Float {
        let x = min(max(t / push, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// The throw's lanes for a step of `dt` seconds seen by `camera`. `snare`: x the
    /// acceleration a particle of strength 1 takes along its way this step; y the speed it has
    /// been given that may pass the top speed, falling after the push; z the light, at the
    /// push's end its size times `light`; w the share of that speed Snare Speed Allowance lets
    /// past. `way`: xyz the throw's way in the camera's plane, signed, w the throw's number;
    /// `axis`: xyz the way across it in that plane, which the throw fans out along, w its
    /// spread. All 0 with no throw, which the steer pass skips.
    func uniform(dt: Float, tuning t: some TuningReading, camera: FlockCamera) -> (
        snare: SIMD4<Float>, way: SIMD4<Float>, axis: SIMD4<Float>
    ) {
        guard let thrown = running, dt > 0 else { return (.zero, .zero, .zero) }
        let most =
            Self.speed * FlockSpace.sphereRadius * abs(thrown.size)
            * t.float(.snareTwistPush)
        // The step from the throw's age to `dt` later, so the push starts in the snare's step.
        let next = thrown.age + dt
        let now = Self.given(next)
        let fading = exp(-max(next - Self.push, 0) / Self.coast)
        let sign: Float = thrown.size < 0 ? -1 : 1
        let way = thrown.way.x * camera.right + thrown.way.y * camera.up
        let across = -thrown.way.y * camera.right + thrown.way.x * camera.up
        return (
            SIMD4(
                most * (now - Self.given(thrown.age)) / dt, most * now * fading,
                Self.light * abs(thrown.size) * now * fading,
                t.float(.snareSpeedAllowance)),
            SIMD4(sign * way, Float(count % 4096)), SIMD4(across, thrown.spread)
        )
    }

    static let source = """
        // How hard a throw picked by `seed` throws particle `identity` at `p`, 0 to 3: by its
        // own number, most a little and a few far, and by a band through the body new to each
        // throw (ADR 0370; the release's too, ADR 0387).
        static float throwStrength(float3 p, uint identity, uint seed) {
            float3 across = inBall(random01(seed + 1u), random01(seed + 2u), random01(seed + 3u));
            // A smoothed triangle wave, not a sine: with `sin` the light came out two units in
            // its last place apart on a kernel pinned to a form and on the rebuilt one, which
            // must agree to one (ADR 0363).
            float wave = fract(\(bandWaves / (2 * Float.pi)) * dot(p, normalize(across + 1e-3))
                               / \(FlockSpace.sphereRadius) + random01(seed));
            float tip = abs(2.0 * wave - 1.0);
            float band = tip * tip * (3.0 - 2.0 * tip);
            float pick = random01(identity * 37u + seed);
            return 3.0 * pick * pick * pick * pick * band;
        }

        // A turn aside of a thrown particle's own, picked by `seed`: a point in the cube from
        // -1 to 1 on each axis, not `inBall`, whose `sin` and `cos` put the light on a kernel
        // pinned to a form and on the rebuilt one two units apart (ADR 0363, 0387).
        static float3 throwTurn(uint seed) {
            return 2.0 * float3(random01(seed), random01(seed + 1u), random01(seed + 2u)) - 1.0;
        }

        // `throwStrength` about a mean of 1, its spread by `spread`: 1 for every particle at
        // 0, the whole spread at 1 (ADR 0391, 0392).
        static float spreadStrength(float3 p, uint identity, uint seed, float spread) {
            return 1.0 + spread * (throwStrength(p, identity, seed) / \(meanStrength) - 1.0);
        }

        \(SnareSpread.source)\(SnarePartMask.source)// How hard the snare's throw throws particle
        // `identity` at `p` (ADR 0370).
        static float snareStrength(float3 p, uint identity, constant FlockUniforms &u) {
            return throwStrength(p, identity, uint(u.snareWay.w) * 7919u);
        }

        // xyz the acceleration the snare's throw gives particle `identity` at `p`, w the speed
        // it has given, which the snare's allowance lets past the top speed: along the throw's
        // way, each particle turned aside its own way and fanned out from the middle; with a
        // spread (ADR 0430), less along the way and more each its own way, every way at 1.
        // `place` is `hitPlaceOf`'s.
        static float4 snareThrow(float3 p, uint identity, float2 place,
                                 constant FlockUniforms &u) {
            if (u.snare.x == 0.0 && u.snare.y == 0.0) return 0.0;
            uint seed = identity * 41u + uint(u.snareWay.w) * 6007u;
            float3 aside = inBall(random01(seed), random01(seed + 1u), random01(seed + 2u));
            float3 way = u.snareAxis.w > 0.0
                ? sprayWay(p, aside, u)
                : u.snareWay.xyz + \(Self.aside) * aside
                    + \(fan) * dot(p, u.snareAxis.xyz) / \(FlockSpace.sphereRadius)
                        * u.snareAxis.xyz;
            float strength = snareStrength(p, identity, u);
            float4 thrown = float4(u.snare.x * strength * way, u.snare.y * strength * length(way));
            // Only the part of the body the throw takes (ADR 0442), the throw's result scaled,
            // not its strength: a scaled strength fused differently in the compiler and moved
            // the whole body's throw by an ulp.
            // Panned, more on the snare's side and less on the other (ADR 0444).
            if (u.stereoLight.w != 0.0) thrown *= stereoHitSide(place.y, u.stereoLight.w);
            return u.snarePart.x > 0.0 ? thrown * snarePart(p, place.x, identity, u).x : thrown;
        }

        // The light of the snare's throw on particle `identity` at `p`: whole on one thrown a
        // quarter as hard as the most, less on one thrown less, none outside the part.
        static float snareGlow(float3 p, uint identity, float2 place,
                               constant FlockUniforms &u) {
            if (u.snare.z <= 0.0) return 0.0;
            if (u.snarePart.x > 3.5) return u.snare.z * snarePart(p, place.x, identity, u).y;
            float glow = u.snare.z * min(\(lit) * snareStrength(p, identity, u), 1.0);
            if (u.stereoLight.w != 0.0) glow *= stereoHitSide(place.y, u.stereoLight.w);
            return u.snarePart.x > 0.0 ? glow * snarePart(p, place.x, identity, u).y : glow;
        }

        """
    /// The band's waves across the body, how far a particle's way turns aside at most, and how
    /// far it fans out from the middle along the camera's up, a radius out, against the throw's
    /// way.
    static let bandWaves: Float = 3
    static let aside: Float = 1
    static let fan: Float = 0.6
    /// What a particle's strength is multiplied by for its light, which is whole from 1: most
    /// particles are thrown a little, and lit by their strength alone the throw lit few.
    static let lit: Float = 4
    /// The mean of `throwStrength` over the flock, 3 · 1/5 · 1/2: a push that keeps its mean
    /// size with each particle its own strength divides that strength by it (ADR 0391, 0392).
    static let meanStrength: Float = 0.3
}
