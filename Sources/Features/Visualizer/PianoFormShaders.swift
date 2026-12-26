import Choreography
import simd

/// A piano's notes in the steer pass: each of the four lanes of `FlockUniforms.notes` a glint
/// (ADR 0253, kind 0) or an answer on the form at the note's place (ADR 0441, `PianoForm.Kind`).
/// An answer acts on the particles of the form near the line of sight through the place, on
/// the side of the form toward the eye, each by a force along the form's own structure there:
/// its surface's normal (a swell, a punch), along the surface out from the place (a run), or
/// in from the side of the frame the key sits on (a press). Each pushes out and back, so what
/// it moves comes back to where it was, and each particle takes 0.85 to 1.15 of the push by
/// its own number: a part of the form moves, never the body as one sheet (rule 17), and the
/// part keeps together rather than scattering into grain. A little light comes with each, a share of the glint's. With every lane a glint
/// the pass does what it did before ADR 0441.
enum PianoFormShaders {
    /// A swell's reach across the line of sight, in world units, its push at a note of size 1
    /// in u/s², and its period in seconds: it rises for the first half and settles back over
    /// the second.
    static let swellReach: Float = 0.16
    static let swellPush: Float = 5
    static let swellSeconds: Float = 0.6
    /// A punch's reach, push and period: narrower, harder and quicker than a swell, and each
    /// particle's way turned by up to `punchSpread` of its own, so it throws a small plume.
    static let punchReach: Float = 0.07
    static let punchPush: Float = 16
    static let punchSeconds: Float = 0.35
    static let punchSpread: Float = 0.8
    /// A run's front's speed out from the place along the form, in u/s, its width and how far
    /// it reaches, and its push along the form's way at a note of size 1.
    static let runSpeed: Float = 0.6
    static let runWidth: Float = 0.04
    static let runReach: Float = 0.4
    static let runPush: Float = 10
    /// A press's reach, push and period.
    static let pressReach: Float = 0.2
    static let pressPush: Float = 4
    static let pressSeconds: Float = 0.5
    /// A pulse's ring's speed out over the branches, in u/s, its width and how far it reaches,
    /// its push along the branches' normal at a note of size 1, its light at the ring and its
    /// hit.
    static let pulseSpeed: Float = 0.7
    static let pulseWidth: Float = 0.06
    static let pulseReach: Float = 0.5
    static let pulsePush: Float = 6
    static let pulseLight: Float = 1
    static let pulseHit: Float = 0.2
    /// The share of a glint's light each kind gives at its place: the run's at its front.
    static let lights = SIMD4<Float>(0.25, 0.35, 1, 0.6)
    /// Where a piano is all the music has (`NoteLead`, ADR 0593), whose notes `NoteLeadShaders`
    /// moves: how many times as wide a swell's and a press's light is, how much of it goes with the
    /// move, and the seconds it fades over.
    static let leadReach: Float = 1.6
    static let leadGlow: Float = 2.8
    static let leadFades: Float = 0.35
    /// The share of a hit it gives what it moves there, whatever its size: past
    /// `LocalTimeShaders.struck`, or the rest that quiet music brings the flock (ADR 0548) takes back
    /// most of a soft note's push.
    static let leadHit: Float = 0.6
    /// The share of a glint's light a note's flash (`FlashField`) has there, whatever its kind, and
    /// how many times as wide its patch is.
    static let leadFlash: Float = 1
    static let leadPatch: Float = 1.7
    /// `kind`'s share of a glint's light.
    static func light(_ kind: PianoForm.Kind) -> Float {
        switch kind {
        case .glint: 1
        case .swell: lights.x
        case .punch: lights.y
        case .run: lights.z
        case .press: lights.w
        case .pulse: pulseLight
        }
    }

    /// The same where a piano leads alone by `lead`.
    static func light(_ kind: PianoForm.Kind, lead: Float) -> Float {
        light(kind) + (max(leadFlash, light(kind)) - light(kind)) * lead
    }

    /// The share of a hit each kind gives what it moves, which lifts its top speed so it
    /// can move, and its light a little.
    static let hits = SIMD4<Float>(0.15, 0.6, 0.2, 0.15)

    /// The lanes as the steer pass reads them: each kind times 4 plus its age; a glint's age
    /// is left out, so with every lane a glint the vector is 0.
    static func lanes(_ lanes: PianoForm.Lanes) -> SIMD4<Float> {
        let ages = simd_min(lanes.ages, SIMD4(repeating: PianoForm.oldest))
        return 4 * lanes.kinds + ages.replacing(with: 0, where: lanes.kinds .== 0)
    }

    static let source = """
        constant float notePush = \(FlockRenderer.notePush);
        constant float noteLight = \(FlockRenderer.noteLight);

        // How an answer's push goes over its `seconds`, at `age`: out over the first half and
        // back over the second, so the speed it gives comes back to 0 and the particle near
        // where it was; 0 after.
        static float outAndBack(float age, float seconds) {
            return age < seconds ? cos(6.2831853 * age / seconds) : 0.0;
        }

        // 1 while an answer of `seconds` pushes, so the top speed it lifts holds the same out
        // and back and the particle comes back as far as it went.
        static float during(float age, float seconds) { return age < seconds ? 1.0 : 0.0; }

        // The light of a note of `size` a piano alone plays, `across` its square distance aside, on
        // the place `NoteLeadShaders` moves.
        static float ledAt(float across, float3 offset, float size, float age,
                           constant FlockUniforms &u) {
            float radius = max(u.reach.x, 1e-3)
                * (\(NoteLeadShaders.radius) + \(NoteLeadShaders.radiusBySize) * size);
            float facing = smoothstep(-0.35, 0.15, -dot(offset, u.noteShape.xyz) / radius);
            return size * facing * exp(-1.4 * across / (radius * radius)) * exp(-age / \(leadFades));
        }

        // The piano's notes on the particle `identity` at `p`, which `hold` binds to a shape
        // or not, where the flock's density rises along `gradient`: adds to its
        // acceleration, its glow and its hit.
        static void pianoNotes(float3 p, uint identity, ShapeHold hold,
                               float3 gradient, constant FlockUniforms &u,
                               thread float3 &acceleration, thread float &glow,
                               thread float &hit) {
            float unlit = glow;
            // How far a piano leads alone.
            float lead = u.riftPunch.w;
            float wider = mix(1.0, \(leadReach), lead);
            float led = 0.0;
            #pragma clang loop unroll(disable)
            for (uint index = 0; index < 4; index++) {
                float4 note = u.notes[index];
                if (note.w <= 0.0) continue;
                float3 offset = p - note.xyz;
                float3 aside = offset - dot(offset, u.noteShape.xyz) * u.noteShape.xyz;
                float answer = u.noteAnswers[index];
                if (answer < 4.0) {
                    // A glint lights, and gently pushes apart, what lies near the line of
                    // sight through it, so it shows as a lit place on the frame.
                    float near = note.w * exp(-dot(aside, aside)
                                              / (u.noteShape.w * u.noteShape.w));
                    // Under Rift Punches the note opens a rift instead (ADR 0499).
                    if (u.riftPunch.x <= 0.0)
                        acceleration += notePush * near * aside / max(length(aside), 1e-4);
                    glow = max(glow, near);
                    continue;
                }
                uint kind = uint(answer * 0.25);
                float age = answer - 4.0 * float(kind);
                float size = note.w / noteLight;
                float across = dot(aside, aside);
                // The form's outward way here: a shape's own normal, or where the flock thins.
                float3 out = p - u.thrown.xyz;
                float3 normal = hold.bound > 0.0 && dot(hold.normal, hold.normal) > 0.25
                    ? hold.normal : -gradient;
                if (dot(normal, normal) < 1e-8) normal = out;
                if (hold.bound <= 0.0 && dot(normal, out) < 0.0) normal = -normal;
                normal = normalize(normal + 1e-6);
                // The side of the form toward the eye, so the far side stays as it is.
                float facing = smoothstep(-0.2, 0.4, -dot(normal, u.noteShape.xyz));
                float own = 0.85 + 0.3 * random01(identity * 29u + 701u);
                if (kind == 1u) {
                    float reach = \(swellReach) * wider;
                    float near = facing * exp(-across / (reach * reach));
                    float swell = outAndBack(age, \(swellSeconds));
                    acceleration += \(swellPush) * own * size * swell * near * normal;
                    led = max(led, ledAt(across, offset, size, age, u));
                    glow = max(glow, \(lights.x) * note.w * near);
                    hit = max(hit, mix(\(hits.x) * size, \(leadHit), lead)
                                       * during(age, \(swellSeconds)) * min(near * (1.0 + lead), 1.0));
                } else if (kind == 2u) {
                    // Wider as it goes, as far as the plume spreads, so what it threw is
                    // brought back.
                    float reach = \(punchReach) * (1.0 + \(punchSpread) * 2.0
                                                    * saturate(age / \(punchSeconds)));
                    float near = facing * exp(-across / (reach * reach));
                    float thrown = outAndBack(age, \(punchSeconds));
                    float3 plume = inBall(random01(identity * 29u + 702u),
                                          random01(identity * 29u + 703u),
                                          random01(identity * 29u + 704u));
                    float3 way = normalize(normal + \(punchSpread) * plume + 1e-4);
                    if (u.riftPunch.x <= 0.0)
                        acceleration += \(punchPush) * own * size * thrown * near * way;
                    glow = max(glow, \(lights.y) * note.w * near);
                    hit = max(hit, \(hits.y) * size * during(age, \(punchSeconds)) * near);
                } else if (kind == 3u) {
                    // A front running out from the place over the form: what it passes is
                    // pushed along the surface away from the place ahead of the front and back
                    // behind it, so it runs out along a strand or a branch the place is on.
                    float front = \(runSpeed) * age;
                    float band = (sqrt(across) - front) / \(runWidth);
                    float near = facing * exp(-band * band)
                        * saturate(1.0 - front / \(runReach));
                    float3 along = aside - dot(aside, normal) * normal;
                    along = normalize(along + 1e-6);
                    acceleration += \(runPush) * own * size * band * near * along;
                    glow = max(glow, \(lights.z) * note.w * near);
                    hit = max(hit, \(hits.z) * size * near);
                } else if (kind == 5u) {
                    // A ring running out from the place over the branches: what it passes is
                    // lit, and pushed out along its normal on the ring's flanks and in at its
                    // middle, the second slope of a bump, so a branch swells out as the ring
                    // passes and settles back where it was.
                    float front = \(pulseSpeed) * age;
                    float band = (sqrt(across) - front) / \(pulseWidth);
                    float near = facing * exp(-band * band)
                        * saturate(1.0 - front / \(pulseReach));
                    acceleration += \(pulsePush) * own * size * (2.0 * band * band - 1.0) * near
                        * normal;
                    glow = max(glow, \(pulseLight) * note.w * near);
                    hit = max(hit, \(pulseHit) * size * near);
                } else {
                    // In from the side of the frame the key sits on.
                    float3 side = note.xyz - u.thrown.xyz;
                    side -= dot(side, u.noteShape.xyz) * u.noteShape.xyz;
                    if (dot(side, side) < 1e-6) side = cross(u.noteShape.xyz, float3(0, 1, 0));
                    side = normalize(side + 1e-6);
                    float reach = \(pressReach) * wider;
                    float near = exp(-across / (reach * reach));
                    float press = outAndBack(age, \(pressSeconds));
                    acceleration -= \(pressPush) * own * size * press * near * side;
                    led = max(led, ledAt(across, offset, size, age, u));
                    glow = max(glow, \(lights.w) * note.w * near);
                    hit = max(hit, mix(\(hits.w) * size, \(leadHit), lead)
                                       * during(age, \(pressSeconds)) * min(near * (1.0 + lead), 1.0));
                }
            }
            // Under Flash Travel a note's light is a chain's (`FlashField`), not a pool's.
            if (u.riftPunch.z > 0.0) glow = max(unlit, lead * \(leadGlow) * led);
        }

        """
}
