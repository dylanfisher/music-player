import Choreography

/// Each swimmer's own shape (ADR 0478), the owner's round 5 at Between Kate And Naomi 2:54:
/// "another shape of emergent boid-like cell ... (infinite?) variety of emergent mini-cells".
/// Under Swimmers Join, and none at 0, a swimmer's place draws from the play's seed
/// (`FlockUniforms.swimJoin.y`) its length, from a short dart to a long eel, and one of a
/// straight body, a curl, a pair or a ring of a few. Each is a force on the particles of the
/// cell, never a drawn offset (rule 17): the length squeezes the cell across its heading and
/// stretches it along (or the other way for a dart), the curl turns the heading round an axis
/// of the place's, the pair pushes the cell's halves (by the particle's number) to either side
/// of its heading, and the ring spins the cell round its own dense middle. The places are a
/// lattice `place` wide whose corners hold the draws, blended between them, so a swimmer
/// crossing from one to the next changes its shape smoothly.
enum SwimmerShape {
    /// The side of the places a shape is drawn per, in world units: a few cells' lengths.
    static let place: Float = 0.3
    /// The forces' strengths, shares of the body's top speed a second: the length's squeeze,
    /// the pair's push apart and the ring's spin. The curl's turn is in radians a second.
    static let stretch: Float = 4
    static let split: Float = 3
    static let spin: Float = 4
    static let turn: Float = 3
    /// The share of places drawn as each kind, in turn: straight, curled and a pair; the rest
    /// are rings.
    static let kinds = SIMD3<Float>(0.25, 0.55, 0.75)

    static let source = """
        // A swimmer's shape at `p` (`SwimmerShape`): x its length, -1 a dart to 1 an eel; y its
        // curl, z its pair and w its ring, 0 to 1; and the axis its curl and ring turn round.
        struct SwimShape {
            float4 kind;
            float3 axis;
        };

        static SwimShape swimShapeAt(float3 p, constant FlockUniforms &u) {
            uint seed = uint(u.swimJoin.y * 16777216.0);
            float3 q = p / \(place);
            float3 base = floor(q);
            float3 f = q - base;
            f = f * f * (3.0 - 2.0 * f);
            SwimShape shape;
            shape.kind = float4(0.0);
            shape.axis = float3(0.0);
            for (uint corner = 0u; corner < 8u; corner++) {
                float3 c = float3(corner & 1u, (corner >> 1u) & 1u, (corner >> 2u) & 1u);
                float3 w3 = mix(1.0 - f, f, c);
                float w = w3.x * w3.y * w3.z;
                int3 at = int3(base + c);
                uint key = (uint(at.x) * 73856093u ^ uint(at.y) * 19349663u
                            ^ uint(at.z) * 83492791u) ^ seed;
                // Six numbers of ten bits from two hashes: eight corners a swimmer, so a hash
                // a number was most of what a swimmer cost (ADR 0569).
                uint drawn = hash(key + 1u);
                float3 one = float3(drawn & 1023u, (drawn >> 10u) & 1023u, drawn >> 22u) / 1024.0;
                uint more = hash(key + 2u);
                float3 two = float3(more & 1023u, (more >> 10u) & 1023u, more >> 22u) / 1024.0;
                float pick = one.x;
                float amount = 0.5 + 0.5 * one.y;
                float4 kind = float4(2.0 * one.z - 1.0, 0.0, 0.0, 0.0);
                if (pick >= \(kinds.z)) kind.w = amount;
                else if (pick >= \(kinds.y)) kind.z = amount;
                else if (pick >= \(kinds.x)) {
                    kind.y = amount * ((drawn & \(1 << 20)u) != 0u ? -1.0 : 1.0);
                }
                shape.kind += w * kind;
                shape.axis += w * normalize(2.0 * two - 0.999);
            }
            float a = length(shape.axis);
            shape.axis = a > 1e-4 ? shape.axis / a : float3(0.0, 0.0, 1.0);
            return shape;
        }

        // The acceleration a swimmer's shape gives the particle `identity` at `p` moving at
        // `v`, the density's slope `gradient` there. Called only while `u.swimJoin.x` is over 0.
        static float3 swimShaped(float3 p, float3 v, float3 gradient, uint identity,
                                 constant FlockUniforms &u) {
            float j = u.swimJoin.x;
            float s = j * u.motion.y;
            SwimShape shape = swimShapeAt(p, u);
            float speed = length(v);
            float3 heading = speed > 1e-6 ? v / speed : shape.axis;
            float g = length(gradient);
            float3 toward = g > 1e-6 ? gradient / g : float3(0.0);
            float3 along = dot(toward, heading) * heading;
            float3 across = toward - along;
            // The length: in across the heading and out along it for an eel, the other way
            // for a dart.
            float3 a = s * \(stretch) * shape.kind.x * (across - along);
            // The curl: the heading turns round the place's axis, either way.
            a += j * \(turn) * shape.kind.y * cross(shape.axis, v);
            // The pair: the halves pushed to either side, until the slope lies to one side.
            float3 side = cross(heading, shape.axis);
            float sl = length(side);
            side = sl > 1e-4 ? side / sl : float3(0.0);
            float hand = (identity & 1u) != 0u ? 1.0 : -1.0;
            a += s * \(split) * shape.kind.z * hand * side * (1.0 - abs(dot(across, side)));
            // The ring: round its dense middle, and held in toward it.
            a += s * \(spin) * shape.kind.w * (cross(shape.axis, toward) + 0.5 * toward);
            return a;
        }

        """
}
