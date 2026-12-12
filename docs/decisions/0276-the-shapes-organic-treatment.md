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

## Amendment: framing (2026-12-10)

The owner, on the ambience-floor stills: "i like the off and fill ambience-floor screenshots
better. but if we have moments where it zooms out, not quite to the point of framing the sphere
on black, that is OK. for the ambience slowly moving through the object, around it, etc, would
be interesting". Every director-on still had been a small, dim form alone on black: the camera
floor followed the whole flock's reach, haze included, and stood the camera back from it.

- **A field form's views stand in its own radii** (`ShapeOrganic.View.radii`,
  `CameraFraming.formDistance`): oblique 1.5, crossing 1.3, along 1.1, among the strands 0.6,
  and a new inside view at 0.35 (`camera.x` 0.3, under the strands' 0.42), for the sphere, the
  galaxy and the torus; a helix's inside is among its strands. The form's edge meets the
  frame's top and bottom at 1.74 radii at the default field of view, so no view frames it
  whole. How much the distance follows the form is the treatment's amount times the field
  forms' weight eased over 2 s (`Frame.follow`), and the floor gives way by as much. Inside
  and among views are 55% of an object's draws.
- **Calm music takes the camera on a journey through the form** (`CameraFraming.Journey`),
  after the owner's thirteenth note: "if it's just a nebulous particle field, you don't
  understand the form. but if we have some hint of form and flow through it, at some point it
  will turn nebulous - but the user understands where they are". On calm music (calm over
  0.4, full at 0.8, eased over 8 s) each showing of a field form opens outside, at 1.3 to 1.5
  of its radii, for 10 to 20 s; glides in over 18 to 22 s to 0.35 to 0.45 radii; stays there
  3 to 8 s; glides out as long; and goes round again. A track draws the lengths and the radii
  once, from a seed stream of its own; the order never changes. A glide eases in and out and
  moves by the radii's ratio, so the form grows on screen at an even pace. The journey's
  clock starts at each showing of a field form and runs by the calm share, so a showing that
  turns calm later still opens outside. Measured over 5 minutes, 4 forms and 8 seeds: a
  showing's camera is at 1.31 radii or farther from 5 s in (the old path's free clock opened
  one at 0.36), under 0.6 radii 38% of the time at most (was 67%), 23.3 s at most at a
  stretch (was 56.6 s), and back out past 1.2 radii within 39.5 s (was 298 s); under 0.09
  radii a second.
- **Inside and among only as calm comes in** (`View.radii(calm:)`): on music that isn't calm
  the inside and among views stand at the along view's 1.1 radii, and move to their own
  0.35 and 0.6 by the calm share. From inside most of the form was behind and beside the
  camera: hard-music stills measured a mean of 2.8 (galaxy) and 5.8 (torus) of 255. The light
  is set for a camera at the oblique view's 1.5 radii, so nearer it is multiplied by the
  square of 1.5 over the camera's radii, at most 2.5, by how much the camera follows the form
  (`Frame.nearLight`). No pixel blur.
- **The calm camera turns with the form's flow**: about the form's axis, the flow's way, at
  0.03 radians a second plus the flow's speed (0.04 to 0.07 measured), eased over 4 s, by the
  calm share and the field forms' weight. The turn is built up a frame at a time in the
  renderer (`CameraFraming.turned`) and applied before the framing's bias, so a new look's
  axis turns the camera on from where it is and the framing's angle to the axis holds. For a
  galaxy and a torus that is along the arms and the ring; for a helix it is round its axis,
  not along it, since the camera looks at the flock's center and can't travel along the axis
  without a new camera target.
- **No jump**: the radii, the follow and the turn to the axis ease; across a change of look
  the camera's distance moves under 0.04 world units a frame at 60 fps (0.029 leaving a field
  form for a shape of places, as the treatment fades over its second), and the journey is the
  same at 10 to 120 fps within 0.0013 units (`ShapeOrganicCameraTests`).
- **Inside, the light is the hold's**: the free flock's light rises from 0.08 of its own to
  0.2 as `organicE.z`, now how far in the camera is by the form's radii (0 from 1.7, 1 from
  0.6), goes to 1, and the held particles' among gain is 8 (was 5). Among the strands the free
  light fell to 0.06 before; the first framing round raised it to 0.6, and the calm stills at
  1.5 radii read as haze, the strands no brighter than it. The particles held by over a tenth
  now measure over 20 times the free flock's light inside (8.6 times at 0.6 and 5).
- **The camera floor acts on measured fog on calm music** (`CameraFloor.heed`). The count
  measures the frame's fog in the fog figure's form: the lit share times one less the spread of
  the frame cells' particles' cube roots over their mean. On music that isn't calm the floor is
  whole, as in quality round 1. On calm music it comes in while that fog is over 0.55 and
  gives way while under, at 1 a second per unit, eased in and out of its ends (a smoothstep
  of the steady rate), so the camera starts to pull out gently. The gate is the track's calm,
  `Ambience.Frame.calm`, the ambience's gate on the calm shown for the track, not the
  moment's: a quiet bar in a hard track keeps the whole floor. The calm signal held to rings
  measures 0.43 to 0.65 with the floor off; with this, `theLitShareHoldsOnACalmSignal` passes
  again (its median lit share was 0.418 under the whole floor). The count's fog is the wrong
  measure inside a form, where it sees no light and no perspective; the drawn frame's
  luminance (`FrameGrid`) is the right input, not built yet.

Tried first: the same gate on every music, at 0.55. On tracks 05, 06, 08 and 09 the stills'
fog went from a median 0.000 (13 of 48 over 0.2) to 0.375 (35 over); the floor fully off gave
0.399 (32 over). The count's fog follows the picture's loosely (a still of 0.71 measured 0.10),
and the calm haze the owner asked for measures as much as the fog round 1 removed, so no bound
on the count keeps both. With the gate on calm music only: median 0.167, 22 over; 06 and 09
are as before (6 and 4 over), 05 rose from 0 to 6 and 08 from 3 to 6, its calm moments seen
from inside.

Consequences: on hard music a field form crosses the frame, larger than it and partly outside
it; seen from inside on hard music the frame is mostly black. On calm music the frame is the
haze close up, fog by the figure (0.4 to 0.6 in the stills), with the form sensed only as
lighter and darker regions. `eachShapeHasNoFogAndNoWhiteCore` (soak) bounds fog at 0.2 for
the shapes on calm music; see the handover for its result.


## Amendment: the form as a body (2026-12-11)

The owner's fourteenth note: "it seems like theres a higher tendency of creating these hard
edged spheres. i like that this can happen sometimes, but it seems quite prevalent now." "i do
like the more soft and organic edged spheres, but want to enable both soft and hard edged".
"one thing to be wary of with the spheres (or any defined shape) is making sure it's not always
directly centerd in the frame. this should be able to happen sometimes, but it's a very
distinct and strong position. we should allow movement outside of it, too, so it's not always
centerd (but it should probably be mostly in the frame in most situations)." "that center shape
that we want to avoid… i don't want it to look like one part of the visualization independently
moves from the rest of it".

**Where the ball comes from.** Measured over the corpus, a frame a second
(`./scripts/visualizer-corpus prevalence`, `Ball`, 131,072 particles, 480 by 270): a ball
(one round lit object holding most of the light, black round it) showed 32.8% of the time, 88%
of it with the camera at the camera floor and 75% of it within a tenth of the frame's center.
It is not the sphere form (6% of its own time) nor the cells look (18%): it is the free flock
and every older formation and shape of places seen from the floor (43.9% of the older
formations' time, 53.5% of the free flock's). The flock fills its bound, a stiff spring past
`reach.x` (`FlockShaders`, `boundPull` 8), the floor stands the camera back until that reach
takes 0.9 of the frame's half height (`CameraFloor.fill`), and the camera looks at the flock's
center. The bound's wall makes the edge hard, the floor makes it whole on black, and the camera
makes it centered.

**Decision** (`FormBody`, drawn from a seed stream of its own so the director's draws keep
their order):

- **The aim**: the whole picture shifts in clip space by up to 0.4 of the frame's half width
  and 0.2 of its half height (`FlockRenderer.aimed`, a translation left of the view
  projection), on two slow waves of 40 to 75 s drawn a track. Every particle moves alike, so no
  part moves apart from the rest; a ball framed whole keeps over 90% of itself in the frame;
  the center is passed through, within a tenth 4.8% of the time. A new track's waves start
  where the aim is, each moving the way it was, so the step stays the drift's own, under 0.0025
  frame halves a frame at 30 fps (the first version eased to a new track's start from wherever
  it was: 0.006). The renderer keeps its own copy (`FormBody.Follow`), a critically damped
  spring at 1 a second, so turning the director off or on eases the aim from rest. The aim is
  scaled by how far the camera is outside the flock, the floor's own factor (one less the
  look's within, takeover and field form's follow), so a view from inside isn't pushed
  sideways. The shading's way, the glints and the mirror's fold read the camera's own matrix,
  not the shifted one, which turned the way with the aim (over a degree at an aim of 0.3 by
  0.15); the shader takes the shift off with `u.body.yz`.
- **The fill**: each showing draws how much nearer than the whole ball the floor frames the
  flock (`nearer`, 0 to 1), and the floor frames the reach from 0.9 of the half height toward
  2 by that times the calm (`CameraFloor.fill(nearer:calm:)`). On music that isn't calm the
  ball stays whole: a fill drawn up to 2 there made the frame an even field of grain, the
  owner's drop complaint (frames of music that isn't calm with fog over 0.2: 5.7% before, 11.6%
  with the first version), and up to 1.3 or 1.1 still did (on six foggy tracks, 263 such
  frames before, 345 and 306). The count's fog takes the nearness back on any music past 0.4
  on music that isn't calm, rising to the calm haze's 0.55 on calm music, at 2 a second per
  unit over (`heldBack`); the count's fog sees the even field only loosely (about half of
  those frames counted under 0.33), so the calm gate does most of it.
- **The edge**: each showing draws the bound's softness evenly from 0 to 1, eased over 4 s.
  At 1 the spring starts 35% inside the reach and pulls 30% as hard, so the flock thins over a
  wide shell; at 0 it is the old wall. Under 0.3, 30% of the showings, the edge reads hard. On
  music that isn't calm the bound takes 0.4 of the softness, rising to all of it on calm music
  (`FormBody.softness(_:calm:)`, `uniforms.body.x`): a soft edge is a halo of thinning light,
  and on five corpus tracks it raised the fog of music that isn't calm (frames over 0.2: 86
  before, 124 with the whole softness, 96 with 0.4, 79 with the wall). Keeping the spring at
  full strength past the reach didn't help (133), so the halo, not particles carried out by
  loud music, is the fog. At softness 1 on track 06's loud music no shell forms at the grid's
  clamp: the stills at 25, 88 and 175 s are as at the drawn softness, the disc's edge a little
  softer. Three more ALU operations a particle in the steer kernel; at 4 million particles and
  1920 by 1080 the steer pass measured 1.13/1.22/1.23 ms (mean, p95, worst) hard and
  1.01/1.11/1.30 calm before, 1.12/1.21/1.24 and 1.04/1.28/1.89 after (a rerun of calm,
  1.34/3.76/4.44, at the same frame GPU time, shows calm's spread is the Mac's load), the
  frame's GPU time 4.28/6.14/6.88 and 3.67/5.16/5.97 before, 4.27/6.09/6.83 and 3.62/5.17/5.37
  after.

**The measure.** "Hard" is an edge falling from 90% to 10% within 0.25 of the ball's radius,
calibrated on five of the owner's screenshots, with 0.02 between the softest hard one (0.23)
and the soft one he likes (0.27), so a ball near 0.25 could be either. A ball the frame cuts
(some of its edge rays leave the frame, at least 15% stay in, and its edge fits a circle as
well as a ball's) counts in a column of its own; it isn't the fault the owner named, but a
hard edge crossing the frame mustn't vanish from the count.

**Measured** (the corpus, a frame a second, `.build/organic/body/round2/prevalence.md`):

| | before | first version | now |
|---|---|---|---|
| ball, % of time | 32.9 | 20.1 | 32.9 |
| hard ball, % of time | 17.6 | 5.7 | 16.4 |
| hard, % of balls | 53.4 | 28.2 | 49.8 |
| centered, % of balls | 75.4 | 9.1 | 5.8 |
| at the whole ball's floor, % of balls | 88.0 | 21.2 | 89.0 |
| ball the frame cuts, % of time | 8.1 | 20.7 | 10.4 |
| fog over 0.2, music not calm, % | 5.7 | 11.6 | 5.7 |
| fog over 0.4, music not calm, % | 2.6 | 3.8 | 2.6 |
| fog over 0.2, calm music, % | 16.5 | 14.9 | 13.9 |

So with the fog held where it was, the ball is as common as before and only a little less
often hard; what changed is where it sits. The ball on music that isn't calm is the price of
keeping that music's frame from turning to an even field, and the soft edge's price is fog
too. Making it rarer there needs a picture that isn't a ball and isn't a field, which this
slice doesn't make.

Not done here: a sphere that moves, bounces or squashes as a soft body; several bands; particles
escaping the bound; the older formations' own organic treatment. The cells look's ball (a
shell of cells swimming outward, seen from the floor) is left to the camera: a camera nearer
to the cells, as `CameraFraming`'s cells distance, is the next proposal.


## Amendment: the body's fourth round (2026-12-11)

The hard ball still showed in 18.8% of the corpus's time, 10.6% as round as a circle. The last
round's ellipsoid and lumps cut the bound's volume and packed the flock into a brighter, harder
egg, and are not tried again. This round tried the three levers its review named, each alone on
six tracks (02, 06, 08, 11, 15 and 26, 2,903 frames, all of it music that isn't calm by the
prevalence tool's gate), then the kept ones together on the corpus. Two runs of the same build
differed by 0.4 points at most, the noise. Stills: `.build/organic/body/round4/`, the 15 pairs at
round 3's moments in `contact-before-after.jpg`.

| six tracks, % of time | before | A, 1.3 by hardness | B, escapees | C, parts | A and C |
|---|---|---|---|---|---|
| ball | 52.1 | 41.4 | 51.8 | 51.4 | 45.8 |
| hard ball | 27.3 | 16.4 | 23.6 | 21.7 | 13.7 |
| round hard ball | 15.9 | 7.5 | 13.3 | 10.1 | 4.9 |
| compact | 86.9 | 80.4 | 86.8 | 86.9 | 83.2 |
| fog over 0.2 / 0.4 | 3.7 / 1.2 | 4.3 / 1.3 | 3.5 / 1.2 | 3.6 / 1.2 | 4.4 / 1.4 |

**Kept, A: a hard edge is framed nearer on music that isn't calm**
(`CameraFloor.fill(nearer:calm:hardness:)`, `notCalmFill` 1.3). The floor's fill rises from the
whole ball's 0.9 toward 1.3 of the half height by how hard the showing's edge is (`hardness`, one
less its drawn softness, 0 with no showing, so the director off keeps the whole ball), so a hard ball is cut by the frame rather than held whole on black, and a soft
one may still sit whole; the off-center aim stays. Calm music is as it was. The count's fog takes
the nearness back from 0.25 on music that isn't calm (was 0.4).

Why nearness raised fog: not the camera entering the mass. Over the frames that turned foggy with
the fill up to 1.5, the camera stood at 0.76 of the whole ball's distance (median), outside the
flock at about 1.5 reaches; the body covered 60 to 75% of the frame with even grain, its edge
past the frame's sides, mostly older formations and the sub-flocks' and torus knot's free haze.
Tried: the showing's nearness up to 1.5 (hard ball 14.5%, fog 6.1/1.4), up to 1.3 (16.4%,
4.9/1.4), by hardness to 1.5 (12.7%, 5.5/1.4) and with the count's bound at 0.25 (13.3%,
5.1/1.4). The count's fog sees the even body loosely: over 0.25 in 78% of the foggy frames and
25% of the rest.

**Kept, C: the flock splits into parts** (`FormBody.centers`, `scale`, `uniforms.parts`). Each
showing draws from a stream of its own whether the flock stays one body (40%) or splits into two
or three parts. Each particle keeps to its own part's bound by its number, with the same spring;
the parts drift apart and merge again over 30 to 60 s in a plane that turns half a turn a period,
their centers at most 0.8 reaches out, where two parts just touch. Each part's radius is
`1 - apart + apart * parts^(-1/3)` of the whole one's, so apart their volumes sum to it. The
count of parts eases, so particles move between parts a few at a time. One round bound is kept
for views from inside (a takeover's too), the cells look, a field the panel's own spread fills
the sphere with (from 0.8, `FlockRenderer.partsApart`), and a drop's compression, which frames
one mass on its measured reach. A first exemption by every spread, linear, the director's spread
and a burst's scatter included, cost the most: the director spreads most music past 0.8 (74 to
96% of the split frames on tracks 02, 11, 17 and 26), and on the six tracks hard balls were 13.8%
without it and 16.9% with it. Split, the panel's full spread left the frame's corners dark
(`aStruckNoteLightsTheFlockAtItsPlace` found it). In the stills the split reads as a body that
is wider, lumpier or waisted, not as separate objects; it lowers the round hard balls most.

**Dropped, B: escapees.** A share of the particles by their accent, the colored tracers first, up
to 30 or 50% on the softest showings, none under the hard softness, given a looser bound: 1.5 to
1.8 times the reach at 15 to 30% of the pull, then each its own wall up to that. Hard balls fell
to 20.5 to 23.6%, fog didn't rise, and on track 26 the tracers reached out as tendrils, which is
what the owner described. But the escapees move the reach the floor frames (80% of the light), so
the camera stood back: on track 11 at 255 s a soft field that filled the frame became a ball on
black with a crisp green rim, the tracers at their farthest walls or, at 1.8 reaches, at the
grid's clamp of 1.57. Spreading their walls and keeping them under 0.75 of the grid's half
width thinned the rim but kept the ball. A crisper ball is the fault this round is for, so B is
dropped; tendrils that don't move the framed reach are left for later.

**Measured** (the corpus, a frame a second): before and after are
`.build/organic/body/round4/full-*/prevalence.md`, both on the phase branch with the drop
compression, after taken before any exemption from the split; final is
`.build/organic/body/round5/full-final/prevalence.md`, with the exemptions above, on the phase
branch at 30f094f7 (the before column wasn't run again there). On the six tracks the final is
hard balls 13.8%, round hard 5.3%, fog over 0.2 3.8%, as without the exemptions.

| the corpus, % | before | after | final |
|---|---|---|---|
| ball, of time | 34.6 | 30.4 | 30.6 |
| hard ball, of time | 18.3 | 8.9 | 9.2 |
| round hard ball, of time | 10.8 | 3.4 | 3.5 |
| hard, of balls | 52.9 | 29.5 | 29.9 |
| centered, of balls | 6.0 | 7.2 | 10.5 |
| at the whole ball's floor, of balls | 89.3 | 22.8 | 23.7 |
| compact, of time | 64.4 | 63.1 | 63.8 |
| ball the frame cuts, of time | 10.2 | 13.6 | 12.9 |
| fog over 0.2 / 0.4, music not calm | 4.2 / 1.5 | 5.0 / 1.8 | 5.0 / 1.7 |
| fog over 0.2, calm music | 13.9 | 10.5 | 11.8 |

Centered balls rose from 6.0% of the balls to 10.5% at the final; the fog of music that isn't
calm rose 0.8 and 0.3 points, under the 5.1 and 2.1 the corpus
measured before the drop compression landed; the calm music's fell, the split's doing, since the
calm framing is unchanged.

**Stills of the final** (`.build/organic/body/round5/sheet.jpg`, before left, at 7a0dd159):
02 at 68 s the cells' ball is larger and crosses the frame's top; 02 at 80 s the ring is larger
and cut by the top and right; 11 at 255 s stays the soft field with its crossing lines, the same
as before; 17 at 33 s, in a drop's compression hold, is one mass, larger; 11 at 128 s and 26 at
60 s, a three-part split at its widest on music that isn't calm, read as one wide field with
one core, no hole at the center and no part leaving the frame, so the centers' distance stays.

**Stills**, the 15 pairs (before left): 02 at 44, 50, 59 s (calm, from inside) are the same; 02
at 68 s the cells' ball is nearer and crosses the frame's left and top, better; 74 s the soft ball
is nearer and larger, better though more of the frame is grain; 80 s the torus is cut by the
frame's top and right, better; 179 and 188 s the same; 308 s the clump a little larger, the same;
06 at 35, 175 and 178 s, 11 at 25 s, 12 at 140 s and 24 at 118 s the same. None is worse; none is
a crisper centered ball. On the six tracks' sheets the kept levers' bodies are larger and cut by
the frame more often, and the split ones wider or waisted.

**Cost**: the bound's split adds, a particle a step, a uniform test and a multiply, and while
split a `fract`, two multiplies, a conversion, a `min`, an indexed load and a vector subtract;
no transcendental. At 4 million particles and 1920 by 1080 the steer pass measured
1.04/1.07/1.21 ms (mean, p95, worst) hard and 1.00/1.01/1.26 calm before, 1.04/1.06/1.09 and
1.00/1.01/1.04 after, the load under 3; the perf states needn't be split at the moment measured,
so the split's own cost is the count above. The uniforms carry `parts`, 48 B more.

**The calm signal's soak** (`theLitShareHoldsOnACalmSignal`, failing since fcdc670d): under the
line 20.3% of the time before and after (bound 10%); this round leaves calm framing as it was.
