import Choreography
import simd

/// The bass's notes in Metal (ADR 0542, `BassNotes`): a pass after the steer that drives each
/// lump's particles its way toward a pace, as forces (rule 17), for as long as its note sounds, so
/// how far it goes is the note's length. The lump's edge is torn by a noise of its sides, its way
/// bends through it, each particle takes its own share and some hold still, and what lies round
/// it is drawn a little the other way, so one part of the body rolls against the rest and none of
/// it moves as a sheet. A quick line's gesture (`Gesture`) takes the dense places and some of the
/// particles, a few swimmers among them, and leaves the rest. It moves nothing outside its lumps, and runs only while a note does.
enum BassNoteShaders {
    static let index = 14
    /// How fast a lump goes at a whole push at the most common strength, in body radii a second;
    /// the share of it that goes back round it; and how fast a particle takes it, a second.
    static let pace: Float = 2.3
    static let back: Float = 0.35
    static let grip: Float = 22
    /// How far the way bends through a lump, against 1 straight.
    static let bend: Float = 0.6
    /// The share of a lump's particles that hold still.
    static let still: Float = 0.12
    /// In a quick line: how fast a particle takes it, how much faster those it takes go and the
    /// share of the swimmers it takes.
    static let quickGrip: Float = 14
    static let quickMore: Float = 1.25
    static let swimmers: Float = 0.35

    /// The seconds after a note lands in which the bass's area takes over from its heave, which starts sooner.
    static let takeover: ClosedRange<Float> = 0.15...0.45

    static func runs(_ frame: BassNotes.Frame?) -> Bool {
        frame?.lumps.contains { $0.push > 0 || $0.before > 0 } == true
    }

    /// The pass's lanes for `frame`, seen by `camera`: how many lumps, then three for each: its
    /// middle from the body's, in body radii, and its push; its way and its radius; its seed, how far it is a quick line's and how much of it is `taken` by now.
    /// For a part of the flock, steered over a few steps, the push is between the last two's. `taken` is the
    /// share of it left out for a particle that hears the bass alone, whose own area answers it
    /// (`ListeningField`).
    static func lanes(
        _ frame: BassNotes.Frame, _ u: FlockUniforms, camera: FlockCamera, taken: Float = 0
    ) -> [SIMD4<Float>] {
        let earlier = u.motion.x > 0 ? u.dense.z / u.motion.x : 0
        func world(_ way: SIMD3<Float>) -> SIMD3<Float> {
            camera.right * way.x + camera.up * way.y + camera.back * way.z
        }
        var lanes = [SIMD4<Float>(0, 0, 0, 0)]
        for lump in frame.lumps where lump.push > 0 || lump.before > 0 {
            lanes.append(
                SIMD4(world(lump.place), lump.push + (lump.before - lump.push) * earlier))
            lanes.append(SIMD4(world(lump.way), lump.radius))
            let over = TrackCharacter.smooth(lump.seconds, takeover)
            lanes.append(SIMD4(lump.seed, lump.quick, taken * over, 0))
        }
        lanes[0].x = Float((lanes.count - 1) / 3)
        return lanes
    }

    static let source = """
        // `ListeningShaders`'.
        static float4 heardOf(uint held);

        // A step of the bass's notes on particle `identity`, which hears `held` of the music's parts, at
        // the place the steer moved it to.
        static void bassHeaved(thread float3 &place, thread float3 &v, float density,
                               uint identity, uint held, bool swimmer,
                               constant FlockUniforms &u, constant float4 *lumps) {
            float dt = u.motion.x;
            if (dt <= 0.0) return;
            float reach = max(u.reach.x, 1e-3);
            float3 q = (canvasIn(place, u) - canvasIn(u.thrown.xyz, u)) / reach;
            float own = random01(identity * 53u + 2903u);
            if (own < \(still)) return;
            if (swimmer && random01(identity * 71u + 907u) > \(swimmers)) return;
            // How far out each may be driven, so none pile on the bound as an arc.
            float limit = 0.8 + 0.7 * random01(identity * 17u + 11u);
            float room = 1.0 - smoothstep(limit - 0.2, limit + 0.25, length(q));
            float heard = swimmer ? 0.0 : heardOf(held).x;
            float3 change = float3(0.0);
            uint count = uint(lumps[0].x);
            for (uint index = 0u; index < count; index++) {
                float4 at = lumps[1u + 3u * index];
                float4 way = lumps[2u + 3u * index];
                float phase = lumps[3u + 3u * index].x * 0.61;
                float quick = lumps[3u + 3u * index].y;
                if (swimmer && quick <= 0.0) continue;
                float3 o = (q - at.xyz) / way.w;
                float far = length(o);
                if (far > 2.4) continue;
                float3 out = o / max(far, 1e-4);
                float side = clamp(1.0 + 0.45 * organicWave(1.6 * out, 0.0, phase)
                                       + 0.3 * organicWave(4.3 * out, 1.0, phase + 2.0),
                                   0.4, 1.9);
                float reached = far / side;
                float lift = 1.0 - smoothstep(0.35, 1.0, reached);
                float round = smoothstep(0.75, 1.05, reached)
                    * (1.0 - smoothstep(1.15, 1.6, reached));
                float3 bent = way.xyz
                    + \(bend) * organicWave3(2.1 * o + phase, 0.0) * (0.4 + 0.6 * own);
                bent = normalize(bent);
                float pace = \(pace) * reach * (0.35 + 1.15 * own) * (lift * room - \(back) * round);
                float grip = \(grip);
                if (quick > 0.0) {
                    float taken = swimmer ? 1.0 : gestureTaken(q, density, identity, phase, u);
                    pace *= mix(swimmer ? 0.0 : 1.0, \(quickMore) * taken, quick);
                    grip = mix(grip, \(quickGrip), quick);
                }
                float take = (1.0 - heard * lumps[3u + 3u * index].z) * at.w * max(lift, round) * (1.0 - exp(-grip * dt));
                float along = dot(v + change, bent);
                float more = pace > 0.0 ? max(pace - along, 0.0) : min(pace - along, 0.0);
                change += take * more * bent;
            }
            v += change;
            place += change * (dt - u.dense.z);
        }

        """
}
