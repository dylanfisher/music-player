/// The mirror's fold in Metal (ADR 0248, 0389), which the steer kernel reads for the share of
/// particles that steer as their image.
enum FlockFoldShaders {
    static let source = """
        // How far a folded particle's own plane stands off the fold's at most, either way, in
        // world units, or its own edge of a sector, in radians (ADR 0389).
        constant float foldSlab = 0.2;

        // Where particle `id`'s plane `plane` stands off the fold's, as a share of `foldSlab`,
        // -1 to 1 and most near 0. A force across the plane steers the folded particles onto
        // it from both sides; reflected across one plane, they all piled onto it and drew a
        // straight line through the body. Each on its own plane, they spread through a slab.
        // Whole 4096ths, so the sum is exact and every kernel rounds it alike.
        static float foldOwn(uint id, uint plane) {
            uint seed = id * 13u + 4021u + 2u * plane;
            return float((hash(seed) >> 20) + (hash(seed + 1u) >> 20)) * (1.0 / 4096.0) - 1.0;
        }

        // Where `p` folds to in the mirror's symmetry (ADR 0248), in the camera's frame so the
        // symmetry faces the screen: across the plane that splits it left from right, then
        // top from bottom, then near from far, or into one sector of a turn about the line
        // of sight, a kaleidoscope; each plane and each sector's edge particle `id`'s own.
        // `back` takes what was worked out there back.
        struct Fold {
            float3 p;
            float3x3 back;
        };

        static Fold foldOf(float3 p, uint id, constant FlockUniforms &u) {
            // The view-projection's first two rows are the camera's right and up, scaled, once
            // the aim's shift (`u.body.yz`) is taken off them.
            float4x4 m = u.viewProjection;
            for (int i = 0; i < 3; i++) {
                m[i][0] -= u.body.y * m[i][3];
                m[i][1] -= u.body.z * m[i][3];
            }
            float3 b = normalize(float3(m[0][0], m[1][0], m[2][0]));
            float3 c = normalize(float3(m[0][1], m[1][1], m[2][1]));
            float3 a = cross(b, c);
            float3x3 frame = float3x3(b, c, a);
            float3 local = transpose(frame) * p;
            float3x3 undo = float3x3(1.0);
            uint planes = uint(u.fold.y);
            if (planes == 0u) {
                float sector = 2.0 * M_PI_F / max(u.fold.z, 2.0);
                float angle = atan2(local.y, local.x) - foldSlab * foldOwn(id, 0u);
                float turn = -sector * floor(angle / sector);
                float co = cos(turn);
                float si = sin(turn);
                float2x2 rotate = float2x2(float2(co, si), float2(-si, co));
                local.xy = rotate * local.xy;
                undo = float3x3(float3(co, -si, 0), float3(si, co, 0), float3(0, 0, 1));
            } else {
                for (uint plane = 0; plane < min(planes, 3u); plane++) {
                    float off = foldSlab * foldOwn(id, plane);
                    if (local[plane] < off) {
                        local[plane] = off + (off - local[plane]);
                        undo[plane][plane] = -1.0;
                    }
                }
            }
            Fold fold;
            fold.p = frame * local;
            fold.back = frame * undo * transpose(frame);
            return fold;
        }

        """
}
