# 0276. The shapes' organic treatment: field forms as force fields

- **Date:** 2026-12-10
- **Status:** accepted

## Context

Phase 99. The shape library's formations (ADR 0260) hold a share of the flock at places spread
evenly over each shape, so a helix, a sphere or a torus reads as a drawing: whole, centered and
clean. The owner wants a form sensed rather than drawn, a minority of its particles tight on its
filaments and the rest following loosely, flowing along it and shedding from it. The first try
spread each particle's place from the form by its own looseness; on a curve that drew fog, a
furred ball round the guide, not loose strands.

ADR 0275 is the cells look, which lands first; this decision takes the next number.

## Decision

### Field forms

**The helix, the galaxy, the sphere and the torus are force fields the flock moves through,
with no places** (`ShapeKind.organicField`, `organicField` in `FlockOrganicShaders`). They are
the kinds whose guide's nearest point has a closed form: a helix's strands, a galaxy's arms, a
sphere's surface, a torus's core ring. Near the guide a particle is drawn in, its motion across
the guide damped, carried along it at the showing's flow and swirled round it; a kick throws the
flesh out. Three wells, each a Gaussian in the distance to the guide:

- **The skeleton**, 0.012 shape radii wide times the girth, for the tight share by identity
  (`organicSkeletal`). Its speed across the line eases toward an aim, at most 1.2 shape radii a
  second toward the line and nearer 6 times the distance a second, at `1 - exp(-30 dt)` a step.
  The core is implicit so no step overshoots at any frame rate: an explicit spring measured a
  turning of 1.88 at 10 frames a second against 0.79 at 120 (`itsSkeletonHoldsAtAnyFrameRate`
  bounds the spread from 10 to 120 at 1.25 times).
- **The flesh**, from a filament a few particles wide to a billow several times the mean, by the
  looseness, the tendril reach and the thickness along the guide.
- **A wide funnel** at 0.8 shape radii, weak, that draws the flock in from around the form.

Separation gives way where the field holds a particle, or the gathered flock packs into the
grid's cells, a lattice of knots. The field keeps the flock's own steering by as much as the
form is faint: its give is the prominence.

**A helix's strand count is continuous** (`organicE.w`, 1 to 6). A new strand is born on the
first, at its radius and girth, with the first's whole pull, and drifts to its own angle,
radius and girth with the count's fraction. Weighted by the fraction instead, the first's
particles that found it nearer lost their pull in one step: across the count 1.9 to 2.1 in steps
of 0.001 the birth's step measured 183 times the median step, and 1.8 times after.

**The shapes of places stay untreated** (the knot, the Möbius strip, the tunnel, cymatics, the
terrains, the attractor, the nova, the fountain, the sub-flocks): treating them loosened their
place springs and the hard soak's occupancy failed. With the treatment on or off they draw bit
for bit the same (`aShapeOfPlacesIsTheSameOnOrOff`).

### The share-weighted hold

`shapeHold` runs both slots of the mix. During a crossfade the wipe hands each particle from one
shape to the other at its own moment, over 15% of the fade. A field slot adds its whole hold by
the particle's share: pull, bound, organic cover, top speed, and the steering it gives up. Pull
and top speed are summed; bound and cover are summed and saturated, as the places' bound is
(their slots' summed share); give starts at 1 and each field slot takes away its share of
`1 - give`. So a field in both slots, helix to sphere, holds a particle whole mid-wipe.

Measured with a probe of `shapeHold` at 4,096 fixed points over a 300-step fade
(`eachParticlesHoldFollowsItsShare`, bound 0.2 of each particle's largest a step):

- A field that ignored its share let go of a particle in one step at the wipe's end.
- A field that fell back to its places in the second slot jumped the flock: 11.5 times the
  median frame's change of velocity (`aFieldFormsFadeIsContinuous`, bound 4).
- A give set by the second slot alone stepped from the prominence to about 1 at the wipe's
  start: 1.0 of its largest, against 1.2e-7 summed.

The light is not scaled by the share. `shapeHold` sets it once after both slots, from the shapes'
look; d4eef626's message said otherwise.

`ShapeOrganic.Frame` stays `.legacy` until its first draw, or its values were NaN and a director
run failed; while a field form has weight in the mix (`holding`) its treatment stays, so a
fading field form keeps its field rather than falling back to its places for a frame. Its size
and off-center follow the field forms' weight in the mix, and a new showing's place eases over
2 s, as the camera does.

### The flock's motion and the order band

The director's looks set a free flock's steering: strong separation, no alignment and a low top
speed, under which the held particles milled round the guide in a soft ball. Under a field form
the steering, top and lowest speed, separation, flow scale, speed spread and streaks ease to the
panel's by the field's share, the prominence times the field forms' weight over both slots
(`FlockOrganicMotion`), and the swarm's jitter and tilt go by the same share. The circling noise
stays. Trails fade by `1 - saturate(5 * share)`: the director's long streaks and trails drew each
held particle as a hair.

That orders the hard flock past ADR 0259's transition band of 0.3 to 0.75: 0.86 to 0.89 under a
form on hard music (director 0.86, helix 0.86, sphere 0.87, torus 0.88, galaxy 0.89). The cause
is the motion ease; changing the skeleton's core or the circling changed nothing. The hard soak counts a sample as under a form where the step's share (`organicD.w`) is
over half and as under none where it is 0, drops those between, and bounds the first at 0.6 to
0.95: above 0.6 the form streams, under 0.95 it still moves as a flock. ADR 0259 is amended to
say so.

### The light

`organicLight` darkens the free flock to 0.08 of its light from a fifth of the prominence up, so
the form has black round it; lights the skeleton at 3 and the flesh at 0.25 a bead, warm from
the light's side and cool from the other; caps the flesh's light at 1.5 times the settling
density's crowding; dims away from a focus plane for depth; and fades particles nearer the lens
than 0.08 to 0.35 world units, so a camera among the strands sees black between them.

### The older formations

Sheets, lattice, rings and columns are untreated in the steer kernel. A treatment that bent
them, uncovered part and hung loose particles on strands ran only with the shapes' kernel, so it
switched in the frame a library shape's weight reached 0; run on its own kernel whenever the
prominence was over 0, it put all four on the heavy kernel untuned, and sheets fell 0.050 from
their planes against `sheetsGatherTheFlockOntoPlanes`' bound of 0.031. Its code is deleted.
`ShapeOrganic` still draws their values and gives them a character.

## Deferred

- **The older formations' treatment**: a field of their own or a tuned bend, against stills,
  in a later slice, with its cost on the kernel measured.
- **The coil family**: each helix strand wound round a coil and looped round itself, clumping
  into beads that travel along it. Its values (`organicF.w`, `organicG`) are drawn each showing
  so a seed's draws keep their order, and nothing reads them yet.
- **Instances**: up to three coils, each with its own values, 80 B each in the uniforms.
- **Framing**: close and inside views whose distance follows the form's radius rather than the
  whole flock's reach, the free light raised near and inside the form, the ambience floor acting
  on measured fog, and a calm camera travelling slowly through and around the form. Every
  director-on still so far is a small, dim form alone on black.
- **Performance**: the `FlockPerfTests` table at 1M and 2M, hard and calm, with and without a
  field form, and the perf lane on mbp2021, are not measured.

## Alternatives considered

- **Places spread by each particle's looseness**, for every shape. On a curve it drew fog round
  the guide, and on the shapes of places it weakened the springs until hard-music occupancy
  failed.
- **An explicit spring for the skeleton.** It chattered across its line at a slow frame rate.
- **Weighting a new strand by its fraction.** It dropped its particles' pull in one step.
- **Keeping the hard band at 0.3 to 0.75 under a form.** The form streams by design; the motion
  ease is what makes it a form and not a ball.

## Consequences

- With the director on, a field form shows as thin bright lines in a streaming flesh, on black.
- The uniforms carry `organicA` to `organicG`, 1,312 B, inside `setBytes`' 4 KB.
- A crossfade between two field forms, or a field form and a shape of places, is continuous for
  the flock and for each particle; the tests above guard it.
