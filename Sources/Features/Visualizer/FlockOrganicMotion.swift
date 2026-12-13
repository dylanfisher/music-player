import Choreography

/// The flock's own motion while a shape's organic field holds the form (ADR 0276). The
/// director's looks set the flock's steering for a free flock: under a field, its strong
/// separation, no alignment and low top speed made the held particles mill round the guide in a
/// soft ball, where the panel's values let them stream along it as a coil. So the motion
/// eases to the panel's as the field comes forward, and the music moves the field's own
/// ranges instead.
enum FlockOrganicMotion {
    /// How far the motion eases to the panel's: the field's prominence times the weight in the
    /// mix of the shapes framed as field forms (ADR 0287), from both slots, which swap halfway
    /// through a crossfade.
    static func share(_ organic: ShapeOrganic.Frame, shapes: ShapeMix) -> Float {
        min(max(organic.a.x, 0), 1) * shapes.organicFramedWeight
    }

    /// `uniforms`' steering, speeds, separation and streaks eased toward `rest`'s by `share`.
    static func ease(_ uniforms: inout FlockUniforms, toward rest: TuningValues, by share: Float) {
        guard share > 0 else { return }
        func eased(_ value: Float, _ tune: Tune) -> Float {
            value + (rest.float(tune) - value) * share
        }
        uniforms.steer.x = eased(uniforms.steer.x, .alignment)
        uniforms.steer.y = eased(uniforms.steer.y, .cohesion)
        uniforms.motion.y = eased(uniforms.motion.y, .topSpeed)
        uniforms.motion.z = min(eased(uniforms.motion.z, .lowestSpeed), uniforms.motion.y)
        uniforms.softSpeed.y = eased(uniforms.softSpeed.y, .forceScale)
        uniforms.flock.x = eased(uniforms.flock.x, .separation)
        uniforms.flock.y = eased(uniforms.flock.y, .flowScale)
        uniforms.macroAt.y = eased(uniforms.macroAt.y, .speedSpread)
        // The swarm's jitter and its tilt of the alignment throw the held particles fast every
        // way, which the streaks draw as fur. Its circling noise stays: it keeps a hard track's
        // flock from settling into one ordered stream (ADR 0259).
        uniforms.order.x *= 1 - share
        uniforms.order.y *= 1 - share
        // The director's long streaks drew each held particle as a hair.
        let streak = min(rest.float(.streakFrames), rest.float(.longestStreak))
        uniforms.look.y += (streak - uniforms.look.y) * share
    }
}
