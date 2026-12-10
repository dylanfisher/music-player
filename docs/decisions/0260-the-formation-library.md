# 0260. The formation library

- **Date:** 2026-12-10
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
  frame was measured). After it the incoming shape's weight rises at most 2.4 a second
  (`riseRate`) to the look's, so no weight moves 0.05 in a frame at 60 fps.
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
