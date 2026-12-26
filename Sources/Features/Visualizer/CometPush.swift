/// What the comets push in the steer pass, and in a hit's strike between the turns (`HitStrike`).
enum CometPush {
    static let source = """
        // Adds what the comets give a particle at `p`, `share` of their push: out from a comet's
        // path and along it for what its head and wake pass, the wake fading toward its end.
        // `hit` is raised by what they strike, and `glow` by the light round their heads.
        static void cometPush(float3 p, constant Comet *comets, float share,
                              thread float3 &acceleration, thread float &hit, thread float &glow) {
            #pragma clang loop unroll(disable)
            for (uint index = 0; index < cometCount; index++) {
                // Those there are come first (`flyingFirst`).
                if (comets[index].shape.y <= 0.0 && comets[index].swirl.x <= 0.0) break;
                Comet comet = comets[index];
                float3 offset = p - comet.head.xyz;
                float along = dot(offset, comet.direction.xyz);
                float3 aside = offset - along * comet.direction.xyz;
                float wake = comet.shape.z;
                float back = clamp(-along, 0.0, wake);
                float3 fromPath = offset + back * comet.direction.xyz;
                float near = exp(-dot(fromPath, fromPath) / (comet.head.w * comet.head.w))
                    * (wake > 0.0 ? 1.0 - back / wake : 1.0);
                acceleration += share * near
                    * (comet.direction.w * aside / max(length(aside), 1e-4)
                       + comet.shape.x * comet.direction.xyz);
                hit = max(hit, comet.shape.y * near);
                // Around the head, out past its radius, lit and whitened past any hit so the
                // comet shows.
                float head = length(offset) / (1.5 * comet.head.w);
                glow = max(glow, comet.shape.w * exp(-head * head));
                // Its swirl stays along all the path it flew, turning what is near it around
                // the path, after the comet has gone.
                if (comet.swirl.x > 0.0) {
                    float3 behind = offset + clamp(-along, 0.0, comet.swirl.y)
                        * comet.direction.xyz;
                    float reach = 2.0 * comet.head.w;
                    float swirl = share * comet.swirl.x
                        * exp(-dot(behind, behind) / (reach * reach));
                    acceleration += swirl * cross(comet.direction.xyz,
                                                  aside / max(length(aside), 1e-4));
                }
            }
        }

        """
}
