import simd

/// The camera's look round from inside the form (item 23's round 4). The owner, on
/// Plastikman's remix of "Alphawave" at 7:24, the torus knot from inside: "camera zooms into
/// center of shape, then does a series of smooth rotations in various ways, as if exploring the
/// shape from within". A held shot the director takes now and then outside hard music's runs
/// of cuts: the eye glides in to `near` of its distance over `enterSeconds`, turns about the
/// center for 16 to 32 s on one continuous path, its axis wandering and its speed swelling and
/// easing, then turns back the way it went and glides out. While it runs, no run of cuts
/// starts (`holding`), so the path is one move. It answers no hit.
/// The panel's Camera Explore, 0 to 1, is how far in the shot goes and how fast it turns; 0
/// never takes it, the camera as before.
struct CameraExplore {
    enum Stage: Equatable {
        case waiting, entering, exploring, leaving
    }

    /// The seconds the camera waits, counting only those it could explore in, before a shot.
    static let waitSeconds: ClosedRange<Float> = 45...100
    /// The glides in and out, and the time inside between them.
    static let enterSeconds: Float = 7
    static let leaveSeconds: Float = 7
    static let exploreSeconds: ClosedRange<Float> = 16...32
    /// The share of its distance the eye stands at, all the way in.
    static let near: Float = 0.35
    /// How long the eye takes to follow the form's looseness, which holds the shot back.
    static let looseSeconds: Float = 1.5
    /// The turn's mean speed in radians a second; it swells and eases by `swell` of it over
    /// `swellSeconds`, and its axis wanders over about `wanderSeconds`.
    static let speed: Float = 0.2
    static let swell: Float = 0.45
    static let swellSeconds: Float = 11
    static let wanderSeconds: Float = 17
    /// What a calm part of a fast track, where the owner liked it (plan entry 4p), does at its
    /// fullest `lean`: the wait counts `waitLift` more of each second, and the shot inside
    /// lasts `longerLift` more.
    static let waitLift: Float = 1.5
    static let longerLift: Float = 0.5
    /// The pace and the calm over which the lean comes in.
    static let leanPaces: ClosedRange<Float> = 0.5...0.8
    static let leanCalms: ClosedRange<Float> = 0.25...0.5
    /// The part's energy (`PartReading`) over which a quiet part stops counting as calm for
    /// the lean, under Praised Leanings (ADR 0502): the owner saw the look round in Lover's
    /// Acid at 5:01, a part at 0.07 on a track whose calm is 0.09.
    static let leanEnergies: ClosedRange<Float> = 0.15...0.4

    /// The share of the light the picture had before the shot under which there is next to nothing to
    /// see from inside, and how many seconds of that end the shot: a form gathered into thin lines
    /// is a hollow from there.
    static let darkShare: Float = 0.35
    static let darkSeconds: Float = 4
    /// How long the light before the shot is averaged over.
    static let lightSeconds: Float = 8

    /// The mean light of the last frame counted (`Director.saw`), nil before there is one.
    var light: Float?
    private var lightBefore: Float?
    private var dark: Float = 0

    private var random: SeededRandom
    private(set) var stage = Stage.waiting
    private var elapsed: Float = 0
    private var length: Float
    /// The turn about the center so far, and the turn the glide out unwinds from.
    private(set) var turn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    private var leftFrom = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    private var leaveStart: Float = 0
    private var depthShown: Float = 1
    private var phases = SIMD4<Float>.zero
    /// How far in the shot is, 0 to 1, times the panel's depth.
    private(set) var share: Float = 0

    init(seed: UInt32) {
        random = SeededRandom(seed: seed ^ 0xE4B1_02E5)
        length = Self.waitSeconds.lowerBound
        length = draw(Self.waitSeconds)
    }

    /// Whether the shot holds the cuts' runs back.
    var holding: Bool { stage != .waiting }

    private mutating func draw(_ range: ClosedRange<Float>) -> Float {
        range.lowerBound + random.next() * (range.upperBound - range.lowerBound)
    }

    /// How far music of `pace` and `calm`, as shown, is a calm part of a fast track, 0 to 1;
    /// a part of `partEnergy` counts as calm too, by `leanings` (Praised Leanings, 0 or 1).
    static func lean(
        pace: Float, calm: Float, partEnergy: Float = 1, leanings: Float = 0
    ) -> Float {
        let quiet = leanings * (1 - TrackCharacter.smooth(partEnergy, leanEnergies))
        return TrackCharacter.smooth(pace, leanPaces)
            * max(TrackCharacter.smooth(calm, leanCalms), quiet)
    }

    /// Steps the shot by `dt`: in the camera tier `tier` (none before the cuts' first frame),
    /// at the depth `depth`, 0 to 1, on music leaning `lean` to a calm part of a fast track.
    /// It starts only where it may explore, and leaves when it no longer may: hard music, a
    /// build toward a planned event, an opening's moves or a look with no shape of its own.
    mutating func step(
        dt: Float, moment: CameraCuts.Moment, tier: CameraTier?, depth: Float, lean: Float = 0
    ) {
        guard depth > 0 else {
            (stage, elapsed, share) = (.waiting, 0, 0)
            turn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
            return
        }
        let allowed =
            tier != nil && tier != .hard && moment.preparation < CameraCuts.preparing
            && moment.opening == nil && !moment.formation.views.isEmpty
        depthShown = depth
        follow(dt: dt)
        let sees = dark < Self.darkSeconds
        let counted = stage == .waiting ? dt * (1 + Self.waitLift * lean) : dt
        elapsed += counted
        switch stage {
        case .waiting:
            guard allowed else {
                elapsed -= counted
                break
            }
            if elapsed >= length {
                let longer = 1 + Self.longerLift * lean
                (stage, elapsed, length) = (.entering, 0, draw(Self.exploreSeconds) * longer)
                phases = SIMD4(
                    draw(0...6.3), draw(0...6.3), draw(0...6.3), draw(0...6.3))
            }
        case .entering:
            if !allowed || !sees {
                leave()
            } else if elapsed >= Self.enterSeconds {
                (stage, elapsed) = (.exploring, 0)
            }
        case .exploring:
            if !allowed || !sees || elapsed >= length { leave() }
        case .leaving:
            if elapsed >= Self.leaveSeconds {
                (stage, elapsed, length) = (.waiting, 0, draw(Self.waitSeconds))
                turn = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
            }
        }
        let eased = { (s: Float) in 0.5 - 0.5 * cos(Float.pi * min(max(s, 0), 1)) }
        switch stage {
        case .waiting: share = 0
        case .entering: share = depth * eased(elapsed / Self.enterSeconds)
        case .exploring: share = depth
        case .leaving: share = depth * eased(1 - elapsed / Self.leaveSeconds)
        }
        if stage == .leaving {
            // Back the shorter way to where it started, as the glide out eases.
            let back = eased((elapsed - leaveStart) / max(Self.leaveSeconds - leaveStart, 1e-3))
            turn = simd_slerp(leftFrom, simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), back)
        } else if stage != .waiting {
            turn = simd_normalize(CameraGlide.rotation(turning(depth: depth) * dt) * turn)
        }
    }

    /// Follows the light: what it is before a shot, and how long it has been dark in one.
    private mutating func follow(dt: Float) {
        guard let light else { return }
        guard stage != .waiting, let before = lightBefore else {
            let before = lightBefore ?? light
            lightBefore = before + (light - before) * SongCues.share(dt, Self.lightSeconds)
            dark = 0
            return
        }
        dark = light < Self.darkShare * before ? dark + dt : max(dark - dt, 0)
    }

    /// Starts the glide out from where the share is, so it doesn't jump.
    private mutating func leave() {
        let s = min(max(share / max(depthShown, 1e-6), 0), 1)
        let start = Self.leaveSeconds * (1 - acos(1 - 2 * s) / .pi)
        (stage, elapsed, leaveStart, leftFrom) = (.leaving, start, start, turn)
        if turn.real < 0 { leftFrom = simd_quatf(vector: -turn.vector) }
    }

    /// The turn's speed this frame, an axis times radians a second, in world space: the axis
    /// wanders on three slow waves, the speed swells and eases on a fourth.
    private func turning(depth: Float) -> SIMD3<Float> {
        let t = elapsed + (stage == .exploring ? Self.enterSeconds : 0)
        let w = 2 * Float.pi / Self.wanderSeconds
        let axis = SIMD3(
            sin(w * t + phases.x), 0.6 + 0.4 * sin(0.7 * w * t + phases.y),
            cos(0.83 * w * t + phases.z))
        let swell = 1 + Self.swell * sin(2 * .pi * t / Self.swellSeconds + phases.w)
        return simd_normalize(axis) * Self.speed * swell * share
    }

    /// `frame` with the shot's share and turn, which the rig reads (`CameraRig.step`).
    func applied(to frame: CameraCuts.Frame) -> CameraCuts.Frame {
        guard share > 0 else { return frame }
        var frame = frame
        (frame.explore, frame.exploreTurn) = (share, turn)
        return frame
    }

    /// What the eye's distance is multiplied by at `share` in.
    static func distance(_ share: Float) -> Float { 1 + (near - 1) * share }
}
