# 0260. The formation library

- **Date:** 2026-12-10 (amended the same day)
- **Status:** accepted (wave 1 of 99u; wave 2 adds its seven audio-reactive shapes here)

## Context

The four spring formations (sheets, lattice, rings, columns) are weights in `FlockUniforms.form`,
one branch each in `formationPull`. Fourteen more formations that way would add fourteen uniform
weights and fourteen branches to the steer pass. 99u adds them through one generic path instead,
in two waves: wave 1 builds the path and seven geometric shapes, wave 2 the audio-reactive ones.

## Decision

### The generic path

- `Formation` gains `helix`, `torusKnot`, `galaxy`, `sphere`, `torus`, `mobius` and `tunnel`,
  appended after `takeover` so the panel's stored indices keep their meaning. `torusKnot`'s label
  is "Torus knot".
- `ShapeKind` (`ShapeMix.swift`) is the shader's code for a shape: 0 none, then 1 to 7 in the
  order above. `Formation.shapeKind` maps a formation to one (none for the older eleven), and
  `Formation.defaultVariant` is the variant a look carries before `ShapeDrive` draws one.
- `ShapeMix` holds up to two entries of kind, variant and weight. `LookShape.shapes` carries it
  and `LookShape.mixed` mixes it with the look's ease: entries are scaled, the same kind and
  variant merge, entries of no kind or no weight drop, and the two strongest stay, strongest
  first (`ShapeMix(strongestOf:)`). `isGeometric` is true while a shape has weight, so a change
  between two geometric looks keeps the axis and spacing.
- A change of look that starts while another still eases (a new track, a drop, N, a section
  during a calm drift) can bring a third shape. Keeping the two strongest dropped the weaker old
  one from about a third to 0 in a frame, and its particles retargeted at once (amended
  2026-12-12, rule 4). Now `ShapeMix.mixed` fades the weakest old shape the new look doesn't
  have as a whole shape fades, its weight less the share, and the new shape weighs nothing until
  it has gone, then rises to whole by the change's end; the stronger old shape fades with the
  share as before. So no more than two shapes have weight, no weight falls faster than the
  change eases, and the change ends when it did. A drop's cut, over no time, is unchanged; a
  morph's beat or a burst's ease brings the new shape in later within the same ease, up to half
  of it when the two old shapes weigh the same.
- Three uniforms at the end of `FlockUniforms` and its Metal twin, in the same order:
  `shapeKinds` (x, y the first entry's kind and variant, z, w the second's), `shapeWeights`
  (x, y the two weights times Formation Pull and the ambience's formation pull; z the shapes'
  radius R, `0.6 * sphereRadius`; w unused) and `shapeParams` (x phase, y twist, z pump,
  w spin).
- A held shape is no clump. Its curves and shells are thin, so its occupancy falls under the
  director's clump line (`clumpOccupancy`, 0.1): held at full pull the shapes sit at 0.07 to 0.10
  with no music, and on hard techno five of them set off the unclump comet 3 to 7 times in
  150 s (`hardTechnoStaysTightWithoutCollapsing` allows 2). A first fix weakened their pull near
  the line as the rings' is, but that held every shape at about half pull in the app (the
  occupancy settled at the line). Instead the director's clump line is lowered by the shapes'
  weight, `clumpOccupancy * (1 - weight)`: a shape holds each particle to its own place, so the
  flock can't clump but onto the shape. The shapes run at full pull.
- `shapePull(p, id, u)` (`FlockFormationShaders.swift`, interpolated into `FlockShaders`
  beside the swarm's source) returns at once when both weights are 0, so no shape costs
  anything while none is up (rule 2). Otherwise each slot with weight is a spring from the
  particle to its own place on the shape, `weight * (target - p)`, worked out by `shapeDelta`
  in the frame of the formations' axis. The steer kernel adds it right after `formationPull`
  and before a macro-event scales the steering down, so a macro-event still wins (rule 3).
- Places come from the particle's index, not its stored number. The number is a 32-bit float
  hash in 0 to 1, and the first build took four `fract(number * k)` of it: all four are one
  scalar's, so the (x, y) pairs lie along one wound line, and `fract(number * 1091.3)` keeps
  about 13 of its 24 bits. `shapeNumbers(id)` gives x and y from the R2 low-discrepancy
  sequence of the index in 32-bit fixed point, which keeps every bit at any count and covers a
  shape evenly (in 64 by 64 cells at 2 million the fullest holds under 3% more than the
  emptiest), and z and w from the shader's integer hash for the jitter. The maps are even by
  area or length: the sphere and the galaxy's disk already were; the torus spreads its tube's
  angle by `shapeEven`, a Newton inversion of `t + k sin(t)` with k the tube's ratio 0.2 / 0.55,
  so the longer outer side holds more; the knot spreads by length the same way, its speed
  taken as `s0 + s1 cos(q t)` (within 3% for the five knots); the Möbius strip spreads across
  its width by the closed form for a density linear in it. Rule 16's other parts (Shape Share,
  the wipe crossfade, the depth cue, the views) are the next step.
- The shapes, R the radius: a helix of 2 or 3 strands of radius 0.32 R along 2.2 R of the axis,
  turned by the twist along its length; a torus knot, (p, q) from the table (2,3), (3,2), (2,5),
  (3,4), (3,5), on a tube of 0.22 R about a core of 0.5 R; a spiral galaxy of 2 to 4 arms out to
  R, wound by the twist; a sphere of radius `(0.55 + 0.3 pump) R` with 0, 2, 3 or 4 lobes; a
  torus of 0.55 R and 0.2 R; a Möbius strip 0.4 R wide about 0.55 R; and a tunnel, a radial
  spring to 0.45 R at the particle's own angle about the axis (so no particle swaps sides) and
  along the axis to the nearest of rings the look's spacing apart, which the phase scrolls. A
  2π wrap of the phase moves the rings exactly one spacing, so the scroll is continuous. Nothing
  pushes a particle along the tunnel; the moving rings carry it.

### ShapeDrive

`ShapeDrive` (`ShapeDrive.swift`) is what the music does to the shapes. The director owns one
and steps it once a frame; with the director off the renderer's `restingShapes` steps one with
no music, so the panel's fixed shape still turns slowly (phase at the unlocked rate, pump 0).
Switching the director on hands the renderer's drive to the new director, and switching it
off hands it back, so the phase, spin and variants go on across the switch.

Its rates are fixed constants the music moves, not panel values (rule 7). Each shows one cue,
the tempo, the build, the kick or the mids, and a wander on top would blur which; the shapes'
strength is Formation Pull, which the director already moves.

- Phase: locked, `2π * bpm / 60 / 16` rad/s, one turn per 16-beat phrase; unlocked 0.15 rad/s;
  in a tunnel `2π (0.3 + 1.5 drive)` rad/s, so the flight's speed follows the drive. It wraps
  at 2π. The tunnel's rings scroll toward the camera: the framing looks down whichever pole is
  nearer, so the renderer tells the director (`Director.cameraAlong`) and the resting drive
  the last frame's dot of the camera's way back with the axis, and the tunnel's rate is
  multiplied by it times 3, held to -1 to 1. A camera crossing the axis turns the scroll
  through 0 over the rate's ease instead of flipping it. This reads the camera the renderer
  has today; 99v2's single camera pose can feed the same number.
- Twist: a helix turns `1 + 0.5 drive` times along its length; a galaxy winds `0.6 + 1.6 build`
  (the director's build, the gather toward a planned event), so its arms tighten in a build.
  One value serves both; it eases over two beats (2 s unlocked).
- Pump: the low onset's pulse at once (the director's on-beat kick while the tempo is locked),
  falling with a 150 ms time constant, the same as the onset pulse's. A calm track keeps
  `1 - 0.7 calm` of it, so its sphere barely breathes.
- Spin: `0.1 + 1.2 mids` rad/s, mids the mean of bands 5 to 10, which the live analysis already
  gives on its 0 to 1 dB scale; a Möbius strip keeps a quarter. It wraps at 4π, not 2π: the
  strip turns by half the spin, so at 2π every particle's place would jump across the strip.
- Phase and spin rates ease over a second; phase and spin accumulate and never reset in a track.
- Variants come from the track's seed (`SeededRandom`, the seed xor `0x0260_5EED`), drawn when a
  look of a new formation starts: strands, knot, arms or lobes. Until then an entry keeps its
  look's default variant.
- Retying: on a phrase's downbeat while a torus knot or a sphere is up, a variant other than the
  current one crossfades in over two beats (1 s unlocked). The entry for that kind is split in
  two whose weights trade over a smoothstep, under 0.05 a frame at 60 fps. A phrase is skipped
  (rule 8) on the look's first frame, while a burst or comet starts, within
  `CameraCuts.afterBurstBeats` of a burst, during a macro-event, while the director's build is
  at `CameraCuts.preparing` or over, or while the look still eases in from another shape, since
  the shader has two slots. Helix strands and galaxy arms are drawn once per look, never retied.
- A change of look can come during a retie from a calm drift, the contrast, a section of the
  map, a burst or a hand-picked look. The retie then finishes within 0.8 s
  (`finishSeconds`), and until it has, the incoming shape weighs nothing: the shader has two
  slots, and the three entries would otherwise drop the weakest at once (a step of 0.17 in a
  frame was measured). After it the incoming shape's weight rises at most 1 a second
  (`riseRate`) to the look's, so it becomes whole over about a second and no weight moves 0.05
  in a frame at 60 fps (amended 2026-12-12: at 2.4 a second it became whole in 0.42 s, quicker
  than any change of look, rule 4).
- `startTrack` reseeds the draws and nothing else, since a shape still showing would jump: the
  phase, spin, twist and their rates ease on, a retie finishes, and a shape showing keeps its
  variant. A shape's next look draws from the new seed once it has gone from the picture (a
  shape is drawn for only when it isn't in the last frame's mix). A seek resets nothing: it
  moves the song's position, not the picture, and the phase and spin have no relation to it.
- A pause's rest (`IdleSleep.apply`) eases the shapes out as it deepens, as it eases the whole
  look out in every rest but the clumps. The clumps rest keeps half the grid formations' pull,
  but the shapes are far thinner than the grid's planes and lines, and held under the clumps'
  own pull a torus packed into a ring of knots (frame contrast 3.3 and 2.0 on two of the 20
  seeds of `pausesAcrossSeedsDoNotCollapseIntoClumps`, 6 of 20 over its line before, 7 with the
  shapes held), so there they ease out fully too.

### Who picks them

- `Formation.hard` gains `torusKnot` and `tunnel`, which a calm track (calm over
  `LookDirector.calmLooks`) never gets. New `Formation.calm` is `mobius`, which a hard track
  (hardness over the new `LookDirector.hardLooks`, 0.6) never gets.
- Weights in `LookDirector.weight`, as the spec gave them: helix `0.4 + 0.5 hardness + 0.3 calm`,
  torus knot `0.3 + 0.9 hardness`, galaxy `0.4 + 0.5 drops + 0.3 calm`, sphere
  `0.3 + 0.8 hardness`, torus `0.4 + 0.4 calm + 0.3 hardness`, Möbius `0.2 + calm`, tunnel
  `0.2 + 0.9 hardness * pace`. Over 200 seeds of a calm and a hard character, helix, galaxy,
  sphere and torus are picked in both, knot and tunnel only in the hard one, Möbius only in the
  calm one.
- Sphere, galaxy and torus fill the frame, so a takeover can end in them (`Formation.framing`).
- Framing (`Formation.cameraFraming`): the helix side-on (axis alignment −0.6), the knot 0.5 and
  a little farther, the galaxy 0.8 from above, the sphere a little farther, the torus 0.8, the
  Möbius strip −0.4 from above, the tunnel down the axis (1.0) and close (0.7); the tunnel's look
  sets `inside`, the inside camera.

## Consequences

- At weight 0 nothing changes: two ribbons renderers, one with real shape kinds and parameters in
  its uniforms at weight 0, give the same positions to the bit. New looks change which looks the
  director picks for a seed, so a test that leaned on seed 1's look at 4 s (`PianoKeysTests`'
  struck note, which a thin helix left with no particles at the key's place) now fixes a field.
- Each shape takes the flock to a mean distance from the particles' own places, measured at
  65,536 particles after 10 s, director off, a command buffer a frame with the occupancy fed
  back as the app runs: helix 0.182 R, torus knot 0.160 R, galaxy 0.187 R, sphere 0.137 R,
  torus 0.134 R, Möbius strip 0.179 R, tunnel 0.134 R (wall and nearest ring), against 1.26 to
  1.32 R for the ribbons. The spec asks 0.15 R. Four miss it, because the flock's separation
  holds each cell near its settling density, which a thin curve can't hold, and pushes the
  particles off their places. Easing each particle's separation by its shape weight was tried
  (a `shapeShare` uniform, `flock.x * (1 - share)`): the shapes then sit 0.029 to 0.051 R off,
  but their occupancy falls to 0.009 to 0.039, and under hard techno the shapes' mean
  occupancy is 0.07 to 0.11, so `hardTechnoStaysTightWithoutCollapsing`, which asks every
  formation for the ribbons' 0.12 and few samples under 0.05, fails for six of them. Halfway
  (`1 - 0.5 share`) the shapes sit 0.11 to 0.16 R off at 0.05 to 0.09; three quarters 0.08 to
  0.12 R at 0.03 to 0.07. The two can't both hold, so the separation stays whole and the shape
  test's bound stays 0.2 R until the orchestrator settles it; Legibility's Shape Share, which
  leaves part of the flock free, should raise the occupancy and let the separation ease.
- The tunnel's particles sit at 0.59 of the distance from the scrolled rings that they sit
  from rings half a spacing off, and drift toward the camera from either side.
- A variant crossfade on the GPU moves the particles' mean speed by at most 0.0022 a frame,
  against 0.012 for the same change made at once.
- GPU time, 1920x1080, the hard state, director on, mean (p95) of 240 frames:

  | | 1M | 2M |
  |---|---|---|
  | HEAD before wave 1 | 2.93 (3.22) ms | 4.94 (5.25) ms |
  | wave 1, no formation fixed | 3.17 (3.34) ms | 4.88 (5.18) ms |
  | torus knot fixed | 2.60 (2.81) ms | 3.93 (4.18) ms |
  | galaxy fixed | 2.51 (2.71) ms | 3.91 (4.29) ms |
  | after the review: no formation fixed | 3.17 (3.29) ms | 4.91 (5.09) ms |
  | after the review: torus knot fixed | 2.58 (2.81) ms | 3.98 (4.25) ms |
  | after the review: galaxy fixed | 2.52 (2.81) ms | 3.82 (4.14) ms |

  The difference without a fixed formation is the looks the seed now picks, not the shapes'
  path: the steer pass at 2M is 2.58 ms against 2.81 before (2.70 after the review). A held
  shape costs less than the free flock, its particles crowding fewer cells, and the even
  places' Newton steps and hashes don't show (steer at 2M: knot 1.53 ms, galaxy 1.59). All stay
  under 8.33 ms.
- On real tracks (`FlockTrackTests`), the Liebing remix of "Where 2D Meets 3D" (hard 0.90) got a
  sphere at 4:53 among 14 looks, mostly mirror; Vapourspace's "Breathe" (calm 0.17, hard 0.23)
  got a torus knot at 0:00, helices at 2:14 and 4:11, a Möbius strip at 4:25 and a galaxy at
  5:28.
- On real tracks, rerun after the review with the same picks: the Liebing remix a sphere at
  4:53; "Breathe" a torus knot at 0:00, helices at 2:14 and 4:11, a Möbius strip at 4:25 and a
  galaxy at 5:28.
- Wave 2 adds `ShapeKind` cases after `tunnel`, a branch each to `shapeDelta` (whose `h` is
  `shapeNumbers(id)`: x, y the R2 pair, z, w hashes), a row each to `ShapeDrive.variants(of:)`
  if it has variants, and drives through `shapeWeights.w`, the one unused slot.

## Amendment, 2026-12-10 (99u Legibility on wave 1)

The shapes measured well against their own places but read poorly from the camera: from each
shape's framing camera, 65,536 particles, only 10% (tunnel) to 72% (sphere) of the light the
held particles gave fell inside the shape's silhouette, the helix and galaxy left 55 to 59% of
it unfilled, the near half was 1.3 to 1.55 times as bright as the far, and a crossfade was a
blur of the two (1.7% of the light nearer one shape than between them).
`ShapeLegibilityTests` measures all this.

- **Shape Share** (`.shapeShare`, Look, 0.1 to 1, default 0.5, orchestrated, rule 7): only the
  first share of the identities take a place, `shapeWeights.w`, and the rest flock. The R2
  places of any first run of indices cover a shape evenly, so a share holds it whole, thinner.
  This settles the conflict above: a held particle's separation eases as the shape comes in,
  `flock.x * (1 - bound * shapeLook.x)`, with `shapeLook.x = min(weight, 1) * free` and
  `free = clamp((1 - share) / 0.2, 0, 1)`. At Shape Share 1, then, the separation stays whole
  (rule 2: no free flock is left to hold the occupancy). The shapes sit 0.028 to 0.051 R off,
  and `hardTechnoStaysTightWithoutCollapsing` passes for all 17 formations (shape occupancy
  0.23 to 0.26). The shape test's bound is back at 0.15 R.
- A held particle also gives up 85% of its other steering (`shapeGive`) as a macro-event's
  does, by the shape's weight alone, not the separation's ease, which goes at Shape Share 1:
  under the jitter's default a torus sits 0.07 R off, not 0.14, and at Shape Share 1 0.09,
  not 0.17. Its floor speed stays,
  or the strands stop drawing and a helix fills 74% of its silhouette.
- **Light by crowding:** a held particle's light is multiplied by
  `min(1, cover / (share * 0.12))` (`ShapeKind.light(share:)`), where `cover` is the shape's
  measured share of the frame (helix 0.025 up to sphere 0.109). A thin curve crowds its light
  onto few pixels, and it went white.
- **The wipe:** with two shapes up, each held particle is on one of them and switches at its
  own moment, `0.85 h.x + 0.15 h.w` (its place along the shape's parameter, plus a hash),
  over an edge of 0.15 of the fade. The wipe runs toward the shape with the larger code
  (kind × 16 + variant), because `ShapeMix` swaps its slots as the weights cross.
- **Shading:** `shapeDelta` gives each kind a normal. The galaxy's and the Möbius strip's turn
  to the camera, so the strip shows no seam. `shapeShade` lights a held particle by
  `2 * mix(1, |n·view|, 0.75) * mix(0.25, 1, max(n·light, 0)) * exp(-0.6 depth / R)`.
  The light (`shapeLight`) is the camera's back, turned 0.7 rad toward its upper left. The
  shading's weight `shapeLook.w` is the shapes' weight, up to 1, and no panel value, since a
  shape without it reads flat (rule 2). It brings in the light by crowding too: at full
  strength from a fade's first frame, both had cut half a helix's light to about 0.4 at a
  weight of 0.001.
- **Framing and views:** the knot, the galaxy, the torus and the Möbius strip are framed
  30 to 45 degrees off their axis, a cone around it (`CameraFraming.axisAngle`), tapered
  where the axis is singular. The Möbius strip is no longer side-on. `Formation.views` lists
  each shape's views as data, the framing's first; `ShapeView.reading` is π/6 to π/4.
- **Spin cap:** `ShapeDrive.spinPerMid` 1.2 → 0.7, so the fastest spin is 0.8 rad/s. At
  1.3 rad/s the knot sat 0.20 R off, the torus 0.24 and the galaxy 0.38. At 0.8 they sit
  within 0.045 R (the Möbius strip keeps a quarter).
- **Time on shape:** a showing counts once it has held 8 beats. For 9 beats from any look's
  start, a shape's or an older formation's (`Director.shapeFloorBeats`, `holdsLook`), live
  entrance bursts, comets, macro-events, takeovers, look changes and the map's section comet
  wait for it or pick a gentle event. A planned drop, a live drop's burst, a hand's pick and
  a new track still come at once (rule 3). A camera cut waits too: a downbeat that draws a
  jump sequence while a look holds starts it on the clock's first bar line after the hold,
  and a running sequence ends at a new look. A sequence starts only on the clock's bar line
  (its count of beats a multiple of 4): a mapped section can start off the beat grid, and a
  sequence counted from there put every flip off the bar (Full Force, section 2 at beat 30,
  a sequence from beat 42). One drawn there waits for the next bar line
  (`CutsAndMelodyTests.aSectionOffTheBarStartsItsSequenceOnTheBar`). No look starts while a macro-event or field takeover
  holds the picture (`Director.takenOver`, past `hidingWeight` 0.5, which the timeline
  recorder reads too), or on a macro-event's release: the change waits, and its draws with
  it (`ShapeHoldTests.noLookStartsUnderATakeover`). The timeline counts a shape formed at
  weight 0.9. The track harness counts it formed when every sixteenth held particle sits, on
  the GPU, within the mean 0.15 R, and reports each showing's seconds to form, seconds
  formed and median distance.

Figures, 65,536 particles, 320x180, the framing camera, 0.35 elevation (placed: the held
particles' light inside the silhouette; filled: the silhouette lit; depth: near half over far):

| shape | placed | filled | holes | depth | off axis |
|---|---|---|---|---|---|
| helix | 0.92 | 0.96 | 0 | 3.54 | 78° |
| torus knot | 0.97 | 0.98 | 0 | 2.47 | 53° |
| galaxy | 0.96 | 0.98 | 0 | 1.83 | 48° |
| sphere | 0.99 | 0.99 | - | 4.86 | 70° |
| torus | 0.99 | 0.98 | 0 | 2.58 | 53° |
| Möbius strip | 0.99 | 0.98 | 0 | 1.30 | 54° |
| tunnel | 0.12 | 0.02 | 0.88 | - | 24° |

- Two fail and stay known issues in `eachShapeReadsFromItsFramingCamera`. The Möbius strip's
  depth is 1.30 against 1.6: a strip a fifth as wide as it is round has little near and far
  to shade. The tunnel, seen from inside, has no silhouette to measure.
- A crossfade reads as one shape or the other: 0.945 of the held light sits nearer one of
  its two places. At 2 million and 1080p the white share is 0.004 to 0.018 (it was 0.032 to
  0.038), against the 0.10 ceiling, with no stops.
- GPU ms, the hard state, 1920x1080, mean of 240 frames, before 99u Legibility → after:

  | | 1M | 2M |
  |---|---|---|
  | this Mac (Mac17,6), no formation | 2.51 → 2.50 | 3.66 → 3.62 |
  | this Mac (Mac17,6), torus knot | 2.55 → 2.49 | 3.73 → 3.67 |
  | this Mac (Mac17,6), galaxy | 2.43 → 2.33 | 3.58 → 3.39 |
  | mbp2021 (M1), no formation | 4.96 → 5.02 | 7.52 → 7.63 |
  | mbp2021 (M1), torus knot | 5.16 → 5.05 | 8.04 → 7.82 |
  | mbp2021 (M1), galaxy | 5.09 → 4.95 | 7.85 → 7.57 |

- On real tracks, rendering at 300k: the Liebing remix showed a galaxy at 4:53 (to form
  5.3 s, formed 9.8 s, 0.18 R) and a tunnel at 8:07 (2.6 s, 7.3 s, 0.08 R). "Breathe" showed
  a torus knot at 0:00 (4.0 s, 27.7 s, 0.07 R), helices at 2:14 (5.0 s, 26.9 s, 0.15 R) and
  4:11 (5.9 s, 7.6 s, 0.17 R), and a galaxy at 5:28 (7.6 s, 3.4 s, 0.18 R). Its Möbius strip
  at 4:25, broken by the map's comet 1.7 s in, is what led to holding that comet too. Under
  hard music, held particles sit 0.15 to 0.5 R off, mostly from the kick's pump: the low
  onset alone takes a silent torus from 0.05 to 0.16 R. The pump is meant to move the shape,
  so the 0.15 R measure is strict there.
- Across the corpus timeline, the share of showings that count rose on every track but one
  (Black Dog, 0.80 → 0.78). The 2D-3D remix went 0.31 → 0.58 and Higher State 0.24 → 0.33.
  Both fall short of the 0.6 band, from older formations broken by their 18 and 29 cuts a
  minute. The median showing forms in 0 to 3 s and holds formed 4.7 to 160 s.
- The hold was first kept to the shape library's shapes, because held on every look it
  failed `DirectorTests.driftedValuesStayInTheirRangesAndNeverJump`: Rotation stepped 3.15
  spans a second 12 s into a vortex look, the drift at its deepest and fastest multiplied by
  the vortex's spin of 2.2, and the base hue 3.01 where a phrase's hue jump landed on the
  drift. That test passed on its seed by its draws. Over seeds 1 to 8, with a map and
  without, 8 of 16 runs stepped past the bound with the narrow hold, up to 4.5 (the hue, seed
  1 with a map; seed 5 with a map 3.69; streak frames 3.2 to 3.8 on seeds 2, 4 and 8). The
  director now paces its fifteen drifted values as it hands them out (`Director.Paced`): a
  step up to three quarters of the pace is taken whole, and past that it bends toward the
  pace, a twentieth under `fastestSpans` (3 spans a second, 6 for top speed and spread in
  the 2 s after a comeback), without reaching it. The worst step over the 16 runs is 2.85,
  and the test runs all 16. A step within the knee lands on the target itself, and at a
  drift depth of 0 nothing is paced: there the looks, jumps and dynamics alone still passed
  the knee (the test pattern's spread at 236 s), and the sum `shown + gap` rounded 17 of
  18,000 frames off the target. `DirectorTests.noDriftLeavesEveryValueUnpaced` needs depth 0
  bit for bit unpaced over 300 s of the test pattern and of hard music.
- With the drift paced, the hold covers every look. Across the corpus timeline (28 tracks),
  the share of showings that count, with the narrow hold (as at 7a4c7627), every look held
  but only a shape kept out of takeovers (A), and every look held and kept out (B, chosen):

  | track | narrow | A | B |
  |---|---|---|---|
  | 01 2D-3D remix | 0.385 | 0.69 | 0.92 |
  | 06 Louder | 0.556 | 0.50 | 0.62 |
  | 17 Higher State | 0.312 | 0.67 | 0.85 |

  A lowered Louder, "So What" and "Koko". B lowers no track, and three more reach the band
  besides 01 and 17: Louder, "One More Time" (0.56 to 1.0) and Chubrub (0.33 to 0.67). No
  figure leaves its band; 15 tracks keep another figure out of one (17 before), the strobe
  and rule 13 among them.
- Cuts a minute on the hard tracks, narrow → B: 2D-3D 18.7 → 24.3, Higher State 29.0 → 16.4,
  Mystery Machine 44.1 → 43.4, Release Your Body 33.5 → 40.7, Chubrub 8.8 → 10.9, Full Force
  6.8 → 20.5. Higher State loses cuts because a sequence still ends at a new look, and hard
  music changes look on its phrases; its looks fell from 2.2 to 1.7 a minute. Letting a
  sequence run on through the hold with its jumps waiting took Full Force to 31 to 36 cuts a
  minute and Release Your Body's time on shape to 0.14, both out of band, so it ends.
  Release Your Body and Mystery Machine were over the 30-a-minute band before this change.
- Their cuts came from nudge-and-flip sequences, which cut on every beat: Release Your Body
  drew three of 64 beats, 64 cuts each in 30 s, and a sequence drawn during a hold now waits
  where it was dropped. A rest of a beat for each cut after a sequence, as such, changed
  little (39.3 and 40.1 a minute), as the phrases' draws already left gaps that long. So the
  rest follows the track's own cuts a minute, eased over 120 s (`CameraCuts.density`): a
  beat a cut at 20 a minute, two at 40. A track that has cut little rests less. Sequences
  drawn at every phrase at 170 BPM settle at 42 to 47 cuts a minute, not 64 to 77
  (`CameraCutsTests.aSequenceRestsByTheCutsItMade`). Across the corpus timeline, cuts a
  minute: 2D-3D 26.5 → 15.7, Higher State 22.3 → 21.5, Mystery Machine 38.3 → 26.6,
  Release Your Body 40.7 → 28.7, Full Force 26.0 → 20.1, Chubrub 5.3 → 5.3; the share of
  showings that count is unchanged on every track (2D-3D 0.92, Louder 0.62, Higher State
  0.85), and no other figure changes band.
- A live drop's burst comes through the hold. Held, hard music whose drops land 8 beats
  after a phrase's change of look lost every burst (`DirectorTests.burstsAre32RealBeatsApart`).
  An entrance's burst still waits. The showing a drop's burst breaks doesn't count: a burst a
  bar or more into the look starts a new look over the scatter, whose showing holds its 8
  beats, and one under a bar in keeps the look, whose shape re-forms after the scatter
  (`DirectorTests.aLiveDropBurstsThroughALooksHold`, map-free).
- `ShapeHoldTests.everyLookShowsLongEnoughToCount` holds every look's showing 8 beats on hard
  techno (camera cuts had broken them) and on ambient music with a map of sections 3 s apart
  (the next section's look had), over four seeds.

## Amendment, 2026-12-10 (99u wave 2: the audio-reactive formations)

- Seven formations join the library, kinds 8 to 14: cymatics (a Chladni plate's nodal
  lines), wave terrain, spectrum landscape, attractor (Lorenz, or Aizawa), nova,
  rain or fountain, and sub-flocks. Their Metal is in `FlockMusicShaders.swift`, which
  `shapeDelta` hands any kind from 8 up to.
- The steer kernel is built three ways from two function constants, `steerShapes` and
  `steerMusic`, and `FlockPipelines.steer(for:)` picks one each frame: with no shape up, a
  kernel without the shape library's code; with wave 1's shapes only, one without wave 2's;
  with an audio-reactive kind in either slot, the whole. A branch alone wasn't free: the
  shapes' code, inlined twice into `shapeHold`, held registers that lowered every
  particle's occupancy, 0.2 to 0.3 ms at 2M on mbp2021 in states with no shape. `shapeHold`
  now calls `shapeDelta` once, in a loop over the two slots kept rolled.
- The music reaches them through three uniforms appended to `FlockUniforms`: `shapeExtra`
  (the nova's shell, the attractor's or rain's speed, the streams' share, the terrain's
  amplitude), `shapeBands` (16 bands, risen in 0.08 s and fallen in 0.25 s) and
  `shapeCenters` (six sub-flock centers). `ShapeMusic` makes them on the main thread; each
  is zero unless its kind is in the mix.
- Cymatics follows the lead note: the piano's when sure, else the synth motif's, else the
  melody's; with none clear, it holds its mode. The analysis gives no octave, so the
  twelve modes are a pitch class's. Its places are projected onto the nodal lines by Newton
  steps, not reached by a flow down the pattern's gradient: a flow stalls on flat ground and
  jitters across a line. A line has no width to hold, so its spring is 3 times a place's,
  which keeps the floor speed's swing under a pixel at 1080p.
- The terrains lie on 12 or 16 rings, not rows, and are framed 57° off their axis, not side
  on: rows seen edge-on merge, and from the side a ring's ridge hides the next.
- The attractor flows: its particles steer toward the field's direction at an even speed
  (`shapeExtra.y`, 0.15 + 0.6 × intensity radii a second), 10 times a second at the
  shape's full weight, so they lag the flow by under 0.05 R and don't cut its loops'
  corners. A flow's rates, and the fountain's gravity of 1.2 R/s² and drag of 0.2 a second
  (its streams are replaced by its jets,
  [0283](0283-the-fountain-as-an-astrophysical-jet.md)), are over the formation pull, which
  `shapeHold` multiplies a delta by and a flow divides out, so the orchestrator's moves of the pull don't change them. Lorenz is
  scaled by 28 and Aizawa by 1.6, which fits each inside 0.97 R. The type drifts on a
  section's start, 2 beats' fade, whether or not the director is busy, while there is
  another to drift to.
- Pruned and held back, after the owner asked for gestural, organic shapes over ones that
  read as a drawing: Thomas's attractor is gone (its particles settled onto small loops of
  their own); Aizawa's and rain are built but not drawn (`ShapeDrive.aizawaShows`,
  `rainShows`) and wait for the organic pass. Rain's drops each fall at 0.6 to 1.4 of its
  speed, so drops that left the cloud together don't fall in bands, and a drop that leaves
  the streams as their share falls keeps falling to re-enter, instead of springing up
  through the rain to the cloud.
- The director doesn't pick the attractor either (`Formation.awaitingOrganicPass`): with its
  flow's rate no longer scaling with the pull, its Lorenz flow fills 0.87 of its figure from
  its framing camera, under the as-seen bar of 0.9, and the owner asked for organic shapes
  over tuning toward that bar. Its as-seen test keeps the filled bar as a known issue
  until the organic measures replace it; its placed bar still holds.
- Nor the nova (`Formation.awaitingOrganicPass`): its bursts spread a hard track's flock to
  an occupancy of 0.30 to 0.32 over five seeds, past the 0.3
  `hardTechnoStaysTightWithoutCollapsing` holds a hard track to, with its reach at 0.85 R
  or its fall eased out as much as with the spec's. That test keeps the nova's case, its
  occupancy bound a known issue, until the organic pass rebuilds the nova.
- Each shape's fog figure stays in the scorecard's band, 0 to 0.2, on hard and calm music,
  and its frame has no white core (`eachShapeHasNoFogAndNoWhiteCore`), with the palette
  fixed to the orbs' hues so the director's draw of palette doesn't move the figures: its
  luma white share, white by every channel, within 0.02 of the sphere's on the same music,
  and its washed-out share, the share of its lit pixels with no channel under 0.6
  (`LightGrid.pastelChannel`, counted by `FrameGrid`), within 0.02 of the sphere's. White
  by the brightest channel is judged as a share of the lit area, and only printed: it
  counts a saturated hue at full, such as cymatics' pink pattern at 0.32 of its lit
  pixels, against the sphere's 0.09, and grows with a shape's lit area; the critics'
  complaint was a washed-out core, which the luma and washed-out shares name. Over five
  seeds both were 0 for every shape; with the color taken out of a render, the washed-out
  share rose to 0.02 to 0.34 and failed the bar on 12 of 13 cases.
- Two switches hold shapes back, by what they hold: `ShapeDrive.aizawaShows` and
  `rainShows` hold a variant of a shape the director still picks (the attractor's Aizawa,
  the fountain's rain), and `Formation.awaitingOrganicPass` holds a whole formation from
  the director's picks, as `awaitingOwner` holds the landscape.
- The fountain joins `Formation.calm`, the set a hard track never gets: on hard music its
  free flock spread between the jets into a fog of 0.26 (the scorecard's band is 0 to 0.2),
  where a calm track's is 0.
- Rain and the fountain re-enter: a stream particle past the floor, on the streams' slot
  by its own wipe, is set back at the top (rain) or at the mouth (fountain), and `previous`
  is rewritten with it, so its trail and streak start fresh instead of drawing a line
  across the picture. (The fountain's mouth and wrap are replaced by its jets, which carry
  their particles round without a jump: [0283](0283-the-fountain-as-an-astrophysical-jet.md).)
  Each particle starts re-entering when the shape's weight passes its own, 0.1 to 0.9 by a
  number of its own, so across a fade in drops appear in the cloud a few at a time, under
  0.2% of the flock a frame (amended 2026-12-12: from a weight of 0.5 for all, every held
  particle below the bottom, 5% of the flock, moved to the top in one frame, rule 4).
- Sub-flocks are three to six balls on a loop; their count changes only on a bar, with
  hysteresis, and a center moves under 0.05 R a frame as two merge.
- A nova is a shell, not an event: it fires only on a kick when it is in the mix, the
  director isn't busy, and a bar (4 beats) has passed, and touches no burst, comet or
  shock. Its kick is a low onset as `FlockEvents.isOnset` counts one, the threshold
  `ElementLayers` uses too. Its shell is lit outward, so the far side is turned from the
  light. It goes out to the spec's 1.0 R, and falls back to rest within the bar: over its
  1.6 s, or the bar less its 0.35 s rise when that is shorter. Firing every 2 beats with a
  1.6 s fall, hard music's kicks restarted it near full, so it swung only 0.77 to 0.85 R,
  less than the sphere's pump, and held the flock wide, at an occupancy of 0.32 on hard
  techno, past `hardTechnoStaysTightWithoutCollapsing`'s 0.3.
- Until the track's character is measured (12 s of sound, or a map), the director picks no
  hard formation or palette: the neutral guess's calm is low enough to let an ambient
  track open on one.
- Spectrum landscape is built but weighted 0 (`Formation.awaitingOwner`) until the owner
  has seen a clip.
- `SynthMotifTracker.motifFrequency` is public, for the lead note. `ShapeView.faceOn` names
  cymatics' face-on view, the one view that doesn't orbit off axis.
- The lane's ratchet on mbp2021, 2M, GPU mean ms at 3456×2234 and 5120×2880: before the
  shaders (1131afb9), with them in one kernel, and with the three kernels.

  | state | before | one kernel | three kernels |
  |---|---|---|---|
  | burst | 6.56, 7.51 | 6.83, 7.77 | 6.40, 7.36 |
  | calm | 6.36, 7.79 | 6.65, 8.10 | 6.12, 7.57 |
  | hard | 6.28, 6.78 | 6.47, 7.02 | 6.12, 6.61 |
  | lightning | 6.33, 6.77 | 6.55, 6.99 | 6.12, 6.54 |
  | macro | 5.32, 5.83 | 5.50, 5.96 | 5.10, 5.58 |
  | takeover | 5.83, 6.76 | 6.12, 7.07 | 5.53, 6.47 |

  Burst is over its recorded 6.11 and 7.18 before the shaders too.
