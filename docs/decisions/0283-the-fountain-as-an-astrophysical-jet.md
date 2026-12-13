# 0283. The fountain as an astrophysical jet

- **Date:** 2026-12-12
- **Status:** accepted; the old fountain and the Fountain Jet lever are deleted, 2026-12-12
  (the owner: "go ahead and delete the old fountain"). The jet is the fountain, with no lever;
  the lever's paragraph and the lever-0 consequences below record what was built first.
  `FlockUniforms.fountain` is now a float3: x the growth, y the seconds since the kick, z the
  balance. The framing paragraph below is amended by ADR 0287 (2026-12-12): the jet takes a
  field form's frame and may leave the frame; the camera no longer pulls back with the power.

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
  to half at 0.45 shape radii. Nothing is placed or moved by a jump: the old wrap is off. A jet
  also draws in what is within 0.3 shape radii of its channel (less near the core), so it is fed
  along its length as well as from the core.
- **Past the bound.** The jets and lobes reach past the flock's bound (1.7 to 1.9 shape radii
  from the center); the bound's spring is taken back where they hold a particle. A flock split
  into parts keeps it.
- **Separation gives way near the structure,** for the free flock too, as the field forms' does
  (ADR 0276): kept, it pushed the flock gathering into the core out along the density grid's
  axes, the four-armed cross of the first round's calm 4 s.
- **Gradual.** `ShapeMusic` grows the jets while the fountain shows, to 1/e of whole in 6 s, and
  shrinks them over 3 s once it doesn't. The disc gathers from the start; the jets begin short
  and slow and lengthen with the growth, and they are fed only as the disc's inflow reaches the
  core.
- **A family, drawn per showing.** The owner's eighteenth note: "the fountain should have
  parameters that enable it to have emergent properties where sometimes it is an extreeme jet,
  long, thin, like the images, but other times it might not be as powerful and create different
  styles of jets". `FountainJets` draws five forces from the track's seed, on a stream of its
  own, as the fountain comes in, so the same track gives the same jets: the **power** (0.3 to
  1.4, the launch speed and so the length), the **collimation** (0 to 1, how narrow near the
  core, how slowly it widens and how hard the channel draws back what strays), the **lobe**
  (size and churn), the **disc** (radius 0.45 to 1 shape radii and its inflow) and the
  **balance** (the weaker side's share of the power, 0.25 to 1, a third of showings alike). They
  ride in `fountainShape` and `fountain.w`.
- **The music.** Within a showing the drive (through the streams' speed, which the rain used
  and the fountain did not, eased) and a little the level raise the power, which lengthens and
  speeds the jets and spins the disc; calm music lowers it. A kick, as strong as the drive, sends
  a knot out along each jet: at the kick the core's particles leave together, the particles
  behind the knot are sped up and those ahead slowed, so they bunch as it travels, and it is lit;
  it fades over a second or two.
- **Light on dark.** By nearness to the structure, falling to half at 0.12 shape radii and to
  0.04 far off, brighter in a jet's channel and three times more in a knot; and divided down,
  as a power of 0.6, where the flock crowds past 1.5 times its settling density, so neither the
  core nor the disc's arms add up to white and the disc stays brighter than the field.
  Particles only; nothing is blurred.
- **Framing.** As far as the fountain shows times the lever, after a calm haze's softening of
  the formation's framing (which left the calm camera looking down the axis), the camera goes to
  66° off the axis at the bias's full weight and back by `1 + 0.75 ×` the drawn power
  (`CameraFraming.jets(power:)`): a long jet is seen whole, a short one is not a dot, and the
  disc shows as an ellipse. The core 0.3 shape radii off the flock's center keeps the whole off
  the middle of the frame from most of the orbit. *Amended by ADR 0287:* the tilt stays; the
  pull-back is gone, the camera stands in the form's radii as a field form's does, and a long jet
  leaves the frame.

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

- `FlockUniforms` grows by 32 B. `FlockShaders.swift` gains one line, the crowding's light.
- The new code runs only in the steer kernels with the audio-reactive shapes' code
  (`steerMusic`), which the kernel-switch test's kernels don't compile.
- With the lever at 0 the picture is the old one bit for bit: a digest of the positions,
  velocities and pixels of the fountain over 10 s of hard and of calm music, 100,000 particles,
  equals the parent commit's.
- **The jet is the fountain** (the owner, 2026-12-12: "the whole point was avoiding the look
  of what lever 0 is"), so the default is 1; the old fountain stays reachable at 0 while the
  lever exists. Two soak tests measure the old fountain's figure and fail at a lever of 1:
  `theStreamsFlowAndReEnter(1)` (the streams' speed along the axis, 0.08 radii a second against
  its floor of 0.56) and `eachShapeReadsFromItsFramingCamera(.fountain)` (filled 0.69 against
  0.9), the fountain's row of the legibility suite. They set the lever to 0, so the old path
  stays covered; `theFountainJetStaysInFrame` covered the jet (since ADR 0287,
  `theFountainJetIsFramedAsAFieldForm`). `eachShapeHasNoFogAndNoWhiteCore`
  passes for the fountain: fog 0, white 0 on calm music.
- Cost: a flow of about a dozen transcendental calls for every particle while the fountain shows
  at a lever above 0, none otherwise.
- Two stills rounds (`FountainStills`): the first showed no jets; the second followed a
  measurement of where the particles were (round 2's README) and the repairs above.

## Deferred

- Two-tone light across the disc and colour along the jets.
- A tilt of the disc that drifts over a showing, and lobes that leave a share of their particles
  out in the field instead of returning them.
