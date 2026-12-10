# 0256. Full 360-degree camera, rhythmic cuts, eased tweens and shape-aware framing

- **Date:** 2026-12-09
- **Status:** accepted

## Context

Phase 99q. The camera from ADR 0244 and ADR 0250 had four limitations:

1. `FlockRenderer.camera` used a fixed world-up `(0, 1, 0)` `lookAt`, which hits a singularity
   straight overhead and flips when crossing either pole. `FlockRenderer.place` also read
   `viewProjection.columns.1.y` for orb screen radii, which collapses to zero overhead and
   turns negative when inverted.
2. `CameraCuts` fired isolated single-frame jumps on phrase downbeats, which read as accidental
   glitches rather than deliberate camera motion, and cleared trails on every view change.
3. On calm tracks, `Director` scaled `orbitSpeed` down by `character.paceScale` alongside
   particle speed, leaving the camera crawling at one flat rate.
4. Every formation used the same neutral camera orbit, even when a shape reads better down its
   axis (`rings`, `columns`), side-on (`sheets`), slightly overhead (`field`, `takeover`), or
   closer in (`vortex`, `shells`).

## Decision

### Full 360-degree quaternion camera

`FlockCamera` stores a unit quaternion (`simd_quatf`) and distance, built from independent
azimuth (yaw around world Y) and elevation (pitch around local X):

```swift
simd_quatf(angle: azimuth, axis: SIMD3(0, 1, 0))
    * simd_quatf(angle: -elevation, axis: SIMD3(1, 0, 0))
```

Its view matrix uses the quaternion-rotated orthonormal basis `(right, up, back)` directly with
no `lookAt` cross product, so elevation sweeps continuously over both poles (`-π` to `+π`)
without flipping.

`FlockRenderer.place` computes vertical projection scale from the length of row 1 of
`viewProjection` (`simd_length(SIMD3(m.columns.0.y, m.columns.1.y, m.columns.2.y))`), which
equals `1 / tan(fovY / 2)` at every orientation, including straight overhead and inverted.
`FlockShaders`'s `foldOf` already reads camera right and up from `viewProjection` rows,
`PianoKeys` unprojects through `viewProjection.inverse`, and `Ambience`'s haze layers are
3D-orthogonal to the wind vector, so none of them break overhead or underneath.

### Rhythmic jump sequences vs. fast eased tweens

`CameraCuts` replaces isolated single-frame cuts with two intentional modes:

- **Rhythmic jump sequences** (hard, non-calm music only): triggered on phrase downbeats
  outside bursts, burst cooldown (`afterBurstBeats`), and drop preparation. Each sequence runs
  for 16, 32, or 64 beats in one of two beat-locked patterns:
  - `.nudgeAndFlip`: a consistent small step in angle, elevation, and distance on beats 1–3 of
    each bar, followed by an opposite-side (`+π`) jump on beat 4.
  - `.everyFourBeats`: clean jumps on beat 1 of every 4-beat bar.
  Each instant jump sets `frame.cut = true`, which clears and restarts trails.
- **Fast eased camera tweens**: section changes outside a rhythmic sequence, non-hard music,
  and returning to baseline after a sequence ends ease smoothly over `0.35...0.75` s via cubic
  smoothstep. Smooth tweens set `frame.tweening = true` and `frame.cut = false`, leaving trails
  intact.

`CameraCuts.Frame` replaces the `0...1` `above` share with a free 360-degree `elevation` offset
in radians. Calm music never runs rhythmic jumps, and `rate == 0` disables all cuts and tweens.

### Smoothly varying ambient orbit speed

`Ambience` adds `orbitSpeed` and `elevationDrift` wanderers (1–7 minute periods, seeded by the
track and crossfaded over `reseedSeconds` on track changes). On calm tracks,
`Ambience.Frame.orbitSpeed` multiplies `Director`'s `orbitSpeed` across a smooth range so the
camera can orbit noticeably faster at times and slow back down while particles stay slow and
trails stay crisp. `Ambience.Frame.elevationSpeed` drives `FlockRenderer.cameraElevation` for
gentle 360-degree vertical drift.

### Shape-aware camera framing

`CameraFraming` defines `axisAlignment` (positive down-axis, negative side-on, 0 neutral),
`elevation` + `elevationWeight`, and `distanceScale`. Each `Formation` supplies its hint in
`Formation.cameraFraming`:

- `rings` / `columns`: down-axis (`axisAlignment > 0`)
- `sheets`: side-on (`axisAlignment < 0`)
- `field` / `takeover`: gentle overhead elevation (`takeover` keeps `distanceScale == 1`
  because `Tune.takeoverZoom` governs its zoom)
- `vortex` / `shells`: closer, immersive distance (`distanceScale < 1`)
- `ribbons` / `lattice` / `mirror`: neutral

`LookShape` holds `framing` and blends it in `LookShape.mixed(with:_:)`, so crossfading
formations crossfades framing smoothly. `CameraFraming.apply` blends the camera orientation
toward the nearer axis pole or perpendicular plane with a gentle quaternion slerp, preserving
an orthonormal 360-degree basis. Future formations (such as phase 99u) only add a case to
`Formation.cameraFraming`.

## Consequences

- Camera motion is free of pole singularities and gimbal flips across full 360-degree X and Y
  orbits; orb projection stays positive and consistent overhead and underneath.
- Hard music gets clearly rhythmic beat-locked jump runs; ordinary view changes tween smoothly
  without wiping trails.
- `Director.swift` and `FlockRenderer.swift` remain under 1,000 lines by keeping framing logic
  in `CameraFraming.swift` and camera math in `FlockCamera.swift`.
- Unit tests in `FlockCameraTests`, `CameraCutsTests`, `CameraFramingTests`, `AmbienceTests`,
  and `CutsAndMelodyTests` cover pole crossings, beat-locked sequences, eased tweens, ambient
  orbit speed variation, and shape-aware framing crossfades.

## Fix pass after the 99q review (2026-12-10)

- **The elevation bias follows the sine of the way, not the wrapped way.**
  `CameraFraming.apply` added `wrapAngle(preferred - elevation) × weight`, which flips from π
  to -π when the camera is opposite the preferred elevation: a snap of 2π × weight (1.7 rad
  for `field`) in one frame, with no cut to clear the trails. It now adds
  `sin(preferred - elevation) × weight`: the same pull near the preference, 0 opposite it, and
  with a weight under 1 the biased elevation never turns back against the orbit's. A smoothstep
  taper near the flip, as the review suggested, would also remove the snap but leaves a slope
  steep enough to turn the camera backwards over the taper's band.
- **Easing to the overhead view picks its way once.** A look's `above` eased the orbit's
  elevation by `wrapAngle(π/2 - elevation) × above`, which snaps by 2π × `above` when the
  camera passes straight under the flock mid-ease. `OverheadView` picks the way to the top
  while `above` is under `OverheadView.picking` and keeps it until it is back there, and
  unwraps the orbit's elevation against the last frame's.
- **Calm section changes turn slowly (rule 6).** Outside hard music a section change still
  starts an eased tween, but the calm gate (`Ambience.calmRange`) stretches it up to
  `calmTweenStretch` (10) times as long and cuts its turn to `calmTurn` (0.4) of the way, so a
  calm track's camera turns at most about 0.5 rad/s instead of whipping at about 11. Music
  that isn't calm keeps the 0.35–0.75 s tween.
- **The trails stay crisp while the calm orbit speeds up**, which the first build didn't do:
  `Ambience.Frame.trailSeconds` is divided by the calm orbit multiplier where it is over 1, so
  a slow trail spans no more of the orbit than at the orbit's own speed.
- **A new track and a seek end a running sequence**, easing back to the front view
  (`CameraCuts.endSequence`). A new track held the last sequence's elevation and distance
  until the next sequence; after a seek the sequence's beats landed off the bar.
- **`Frame.tweening` is gone**: nothing but tests read it.
- **Framing has no panel value, on purpose.** The framing's pull is the formation's own,
  crossfaded with the look, and scaled by the director's `formationPull`; its strengths
  (`axisBiasStrength`, `elevationBiasStrength`) stay fixed because 99v2 replaces the bias with
  shots given relative to the formation's axis, and 99u's views that read. A panel row now
  would be removed then.

## Quality round 1: the camera's floor (2026-12-10)

Fog, grain from edge to edge with no form and no black, was on 55% of the corpus's stills. It
was the camera inside or against the flock: the panel's nearest distance (1.5) frames a flock
filling the unit sphere at 69% of the frame, a spread flock with the haze's reach reaches 1.3
to 1.6, the formations' distance scales go to 0.85, and the inside move put the camera at 0.6
of the distance on any formation (vortex, helix, rings), not only the tunnel.

- **The GPU measures the flock's reach.** The occupancy count, twice a second, also adds each
  grid cell's light into 32 shells about the center; the reach is the radius holding 80% of it
  (`CameraFloor.reach`). It costs one atomic add per occupied cell in a pass that runs every
  half second, nothing per frame or per pixel.
- **The camera stands no nearer than where that reach takes 0.9 of the frame's half height**
  (`CameraFloor.least`), eased over 1.5 s so it never jumps. A farther look is left alone.
- **Only a formation seen from inside lowers the floor**: the tunnel (`LookShape.within`) and
  a takeover, whose zoom into the field the owner asked for (ADR 0248). The inside move alone
  comes as close as the floor lets it, which still moves it in on a gathered flock.
- **The particles' light falls by the square of the distance the floor adds** past the
  panel's nearest (`CameraFloor.light`): a flock seen from farther covers fewer pixels, each
  holding more of its light, which would otherwise clip.

On tracks 05, 06, 08 and 09 the stills' fog fell from a median 0.47 (37 of 47 over the band)
to 0.00 (8 over), the 8 being takeovers and the tunnel. A spread vortex now draws as a ball
with a swirl and the free particles round a held shape as a halo with black beyond. A first
build at 85% and 0.8 drew the held shapes small inside their halo; 70% and 0.95 brought the
halo back over the frame's edges; 80% and 0.9 sit between.
