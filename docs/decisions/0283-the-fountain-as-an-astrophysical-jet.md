# 0283. The fountain as an astrophysical jet

- **Date:** 2026-12-12
- **Status:** accepted

## Context

On 2026-12-12 the owner sent a screenshot of the fountain, a small blown-out white cone dead
centre over an even field of streaks, with three pictures of astrophysical jets (Centaurus A, a
black hole's accretion disc, Hercules A), and wrote: "the fountain is too abrupt looking. i was
imagining more of a galactic space fountain type of phenomena". Read together, the pictures show
two long jets leaving a compact core both ways along an axis, narrow near the core and flaring
far out into turbulent lobes, fed by a disc swirling round the core, tilted to the viewer.

What made the fountain (kind 13, variant 1, ADR 0260) abrupt:

- **It arrives in one frame.** A shape's weight rises at `ShapeDrive.riseRate`, 2.4 a second,
  so the fountain is whole within half a second. Its streams re-enter (`shapeWrap`) only from a
  weight of 0.5, and that switch is a step: in the frame the weight passes 0.5, every stream
  particle below the pool, 0.9 shape radii down the axis, is moved to the mouth with the launch
  velocity, and the rest of the streams, falling together under the same gravity, follow a
  moment later. The fountain starts as a burst out of a point. Leaving, the wrap stops in the
  frame the weight passes back under 0.5, and the streams drop away.
- **Everything passes through one point.** The mouth is 0.05 shape radii wide and every stream
  particle is put back there, a few per frame, launched at 1.4 to 1.7 radii a second with 0.25
  radii a second sideways: a short ballistic cone whose light all crosses one spot, the white
  core of the screenshot. A particle disappears at the bottom and appears at the mouth.
- **The flock is not part of it.** Half the particles, the free flock, feel nothing from the
  fountain: an even field of streaks behind a small figure, centred, seen side-on.

## Decision

**One lever, Fountain Jet** (`Tune.fountainJet`, the Look group, 0 to 1, default 1), in
`FlockUniforms.fountain.x`. At 0 none of the new code runs and the fountain is the old one
exactly: the shader's new branches all test the lever, and the old forces are returned
untouched where it is 0. It is not Form and Field (ADR 0282): that lever makes a form's field
follow its form; this one replaces the fountain's form, and the two are judged apart.

The fountain becomes one flow, set by where a particle is, in `FlockFountainShaders`:

- **A disc** across the axis, round a core 0.3 shape radii off the flock's center: thin, a
  little thicker outward, spinning faster toward the core (its angular rate falls as
  `(1 + r / 0.2)^-1.5`) and spiralling in, slower along two arms that wind with the radius, so
  it gathers in a spiral.
- **A core** that turns the inflow into the jets, both ways along the axis.
- **Two jets**, narrow near the core, widening slowly, then flaring; a particle inside keeps its
  way out and opens with the channel, one outside is drawn in. They slow into **lobes** that
  churn (`organicWave3`) and fall back toward the disc. **Everywhere else** the flow drifts
  slowly back to the disc's rim.
- **Every particle takes part.** The Shape Share's particles ease to the flow at 3 a second;
  the free flock at up to 1.2 a second by its nearness to the disc, jets and lobes, which falls
  to half at 0.45 shape radii. Nothing is placed or moved by a jump: the old wrap is off.
- **Gradual.** `ShapeMusic` grows the jets while the fountain shows, to 1/e of whole in 6 s, and
  shrinks them over 3 s once it doesn't. The disc gathers from the start; the jets begin short
  and slow and lengthen with the growth, and they are fed only as the disc's inflow reaches the
  core.
- **The music.** The drive (through the streams' speed, which the rain used and the fountain
  did not) and a little the level lengthen and speed the jets and spin the disc: calm music
  leaves a slow disc with short faint jets. A kick sends a knot out along each jet: at the kick
  the core's particles leave together, the particles behind the knot are sped up and those
  ahead slowed, so they bunch as it travels, and it is lit; it fades over a second or two.
  `ShapeMusic` keeps the seconds since the last kick and the drive it came with.
- **Light** by nearness to the structure, brighter in a jet and in a knot, dimmer in the field
  away from it; and divided down where the flock crowds past 1.5 times its settling density, so
  neither the core nor the disc's arms add up to white. Particles only; nothing is blurred.
- **Framing.** As far as the fountain shows times the lever, the camera's framing goes from the
  fountain's side-on bias to 66° off the axis (`CameraFraming.jets`): the jets run across the
  frame and the disc shows as an ellipse. The core off the flock's center keeps the whole off
  the middle of the frame from most of the orbit.

## Alternatives considered

- **Reusing Form and Field:** it would tie the jets to the field forms' look; the owner judges
  the fountain on its own.
- **Keeping the wrap and widening the mouth:** the jump stays, and a jet fed by teleporting
  particles can't be fed by a disc.
- **A role per particle** (disc, jet, lobe by identity): the roles would need a clock per
  particle to move between them; a flow set by place moves particles through all of them with no
  state.
- **A growth timer in the shader from the shape's weight:** the weight is whole in half a
  second; the growth needs seconds, which only the CPU keeps.

## Consequences

- `FlockUniforms` grows by 16 B. `FlockShaders.swift` gains one line, the crowding's light.
- The new code runs only in the steer kernels with the audio-reactive shapes' code
  (`steerMusic`), which the kernel-switch test's kernels don't compile.
- With the lever at 0 the picture is the old one bit for bit: a digest of the positions,
  velocities and pixels of the fountain over 10 s of hard and of calm music, 100,000 particles,
  equals the parent commit's.
- Two soak tests measure the old fountain's figure and fail at the default lever of 1:
  `theStreamsFlowAndReEnter(1)` (the streams' speed along the axis, 0.08 radii a second against
  its floor of 0.56) and `eachShapeReadsFromItsFramingCamera(.fountain)` (filled 0.69 against
  0.9). They are left as they are, for the owner to decide. `eachShapeHasNoFogAndNoWhiteCore`
  passes for the fountain: fog 0, white 0 on calm music.
- Cost: a flow of about a dozen transcendental calls for every particle while the fountain shows
  at a lever above 0, none otherwise.
- One stills round (`FountainStills`) is the exit; no tuning round followed.

## Deferred

- Two-tone light across the disc and colour along the jets.
- A tilt of the disc that drifts over a showing, and lobes that leave a share of their particles
  out in the field instead of returning them.
