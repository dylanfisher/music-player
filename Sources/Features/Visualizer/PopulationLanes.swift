import Choreography
import simd

/// The populations (ADR 0457, `Populations`) in the uniforms and the steer pass: the species'
/// rows over the chase matrix by the share, each species' hits and light. All 0 at a share of
/// 0, where the species' field and the steer pass take the paths they had before.
enum PopulationLanes {
    /// Fills the populations' lanes from the director's `frame`, and raises the species'
    /// weight to the populations'; leaves them 0 for none.
    static func fill(_ uniforms: inout FlockUniforms, _ frame: Populations.Frame?) {
        guard let frame, frame.share > 0 else {
            uniforms.population = .zero
            uniforms.populationHit = .zero
            uniforms.populationLight = .zero
            uniforms.populationRows = (.zero, .zero, .zero)
            uniforms.populationAt = (.zero, .zero, .zero)
            return
        }
        // The chase matrix's row for species `s` (`taste` in `SwarmShaders`): its own at the
        // self pull, the next chased, the one before fled.
        func old(_ s: Int) -> SIMD3<Float> {
            var row = SIMD3<Float>(repeating: -FlockRenderer.speciesChase)
            row[s] = FlockRenderer.speciesSelf
            row[(s + 1) % 3] = FlockRenderer.speciesChase
            return row
        }
        func row(_ s: Int, _ aim: SIMD3<Float>) -> SIMD4<Float> {
            SIMD4(old(s) + frame.share * (aim - old(s)), 0)
        }
        uniforms.population = SIMD4(
            frame.share, Populations.core, Populations.warp, Populations.uneven)
        uniforms.populationHit = SIMD4(frame.hits, 1)
        uniforms.populationLight = SIMD4(frame.light, 1)
        uniforms.populationRows = (row(0, frame.bass), row(1, frame.voice), row(2, frame.drums))
        uniforms.populationAt = (
            SIMD4(frame.bassAt, frame.pulls.x), SIMD4(frame.voiceAt, frame.pulls.y),
            SIMD4(frame.drumsAt, frame.pulls.z)
        )
        uniforms.species.x = max(uniforms.species.x, frame.weight * FlockRenderer.speciesScale)
    }

    /// The steer pass's function: a species' share of the hits that move and light it.
    static let source = """
        // A population's light (ADR 0457): dimmed while its layer is gone, and its hits' glow
        // by its share of them, the drums' the most. Its share of the hits' pushes isn't
        // built: any branch for it in the steer pass changed the old path's rounding.
        static float ownLight(float number, float glow, constant FlockUniforms &u) {
            uint kind = speciesOf(number, u);
            return u.populationLight[kind] * (1.0 + (u.populationHit[kind] - 1.0) * glow)
                / (1.0 + glow);
        }

        // A population's pull to its centre at `p`, undone by the steer pass's species weight
        // and crowd. Soft and uneven, so a body is a loose cloud, not a ball: the place a cell
        // is drawn to is bent by slow sines of the cell's place (lobes that change), the grip
        // varies from place to place (ragged edges, loose arms), and it eases near another
        // playing population's centre, so particles pass into a neighbour and back.
        static float3 placePull(float3 p, uint s, float crowd, constant FlockUniforms &u) {
            float t = u.motion.w;
            float k = float(s);
            float3 q = p * 2.3 + float3(1.7, 4.1, 2.9) * k;
            float3 bend = 0.5 * float3(sin(q.y + 0.31 * t) + sin(1.7 * q.z - 0.23 * t),
                                       sin(q.z + 0.27 * t + 1.3) + sin(1.6 * q.x + 0.19 * t),
                                       sin(q.x + 0.29 * t + 2.1) + sin(1.8 * q.y - 0.21 * t));
            float3 r = q * 2.1;
            float patchy = 0.5 + 0.35 * sin(dot(r, float3(1.3, 0.9, 1.1)) + 0.37 * t + 2.0 * k)
                + 0.35 * sin(dot(r, float3(-0.7, 1.4, 0.8)) - 0.29 * t);
            float grip = 1.0 - u.population.w * saturate(patchy);
            float near = 0.0;
            for (uint o = 0; o < 3u; o++) {
                if (o == s || u.populationAt[o].w <= 0.0) continue;
                near = max(near, 1.0 - smoothstep(0.0, u.population.y,
                                                  length(u.populationAt[o].xyz - p)));
            }
            grip *= 1.0 - 0.6 * near;
            float4 at = u.populationAt[s];
            float3 to = at.xyz + u.population.z * bend - p;
            // Past the core the pull eases to 40% over another core and a half: a loose
            // halo with ragged arms round each body rather than a hard rim.
            float far = length(to);
            grip *= 1.0 - 0.6 * smoothstep(u.population.y, 2.5 * u.population.y, far);
            return at.w * grip * crowd / max(u.species.x, 1e-3) * to / max(far, u.population.y);
        }

        // The species' forces as `speciesField` makes them, from the populations' rows in
        // place of the chase matrix, and each one's pull to its centre: a kernel of its own,
        // so the old one is as it was. The steer pass scales a species' force by the species'
        // weight and divides it by the cell's density + 1; the pull is written undone by both,
        // so it reaches the particle at its own size in any crowd.
        kernel void populationField(texture2d<float, access::read> atlas [[texture(0)]],
                                    texture3d<float, access::write> forces [[texture(1)]],
                                    constant FlockUniforms &u [[buffer(0)]],
                                    uint2 pixel [[thread_position_in_grid]]) {
            int cells = int(u.grid.x);
            int columns = int(u.grid.y);
            int3 cell = int3(int(pixel.x) % cells, int(pixel.y) % cells,
                             int(pixel.y) / cells * columns + int(pixel.x) / cells);
            float h = 4.0 * u.grid.z / u.grid.x;
            float3 slope[3];
            for (uint s = 0; s < 3u; s++) {
                slope[s] = float3(
                    speciesIn(cell + int3(2, 0, 0), s, atlas, cells, columns)
                        - speciesIn(cell - int3(2, 0, 0), s, atlas, cells, columns),
                    speciesIn(cell + int3(0, 2, 0), s, atlas, cells, columns)
                        - speciesIn(cell - int3(0, 2, 0), s, atlas, cells, columns),
                    speciesIn(cell + int3(0, 0, 2), s, atlas, cells, columns)
                        - speciesIn(cell - int3(0, 0, 2), s, atlas, cells, columns)) / (2.0 * h);
            }
            float crowd = 1.0 + speciesIn(cell, 0u, atlas, cells, columns)
                + speciesIn(cell, 1u, atlas, cells, columns)
                + speciesIn(cell, 2u, atlas, cells, columns);
            float3 p = canvasOut(((float3(cell) + 0.5 - u.gridShift.xyz) / float(cells) * 2.0 - 1.0)
                                 * u.grid.z, u);
            for (uint s = 0; s < 3u; s++) {
                float3 row = u.populationRows[s].xyz;
                float3 force = row.x * slope[0] + row.y * slope[1] + row.z * slope[2];
                if (u.populationAt[s].w > 0.0) force += placePull(p, s, crowd, u);
                forces.write(float4(force, 0.0), uint3(cell) + uint3(0, 0, s * uint(cells)));
            }
        }

        """
}
