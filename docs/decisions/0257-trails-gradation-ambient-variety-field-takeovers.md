# 0257. Trails gradation, ambient variety and energetic field takeovers

- **Date:** 2026-12-09
- **Status:** accepted

## Context

Phase 99r. Three things made tracks look alike:

1. The slow trails (ADR 0248, ADR 0252) were on for calm music and off for the rest. The only
   gate was the flock's top speed against Trails End at Speed, so every calm track ran the
   same trail-heavy look and no fast track ever left a trail.
2. Calm tracks differed only by the wanderers' seeds, which move values inside fixed ranges.
   The push of the haze, the pull of the formations, the spread and the pace were the same
   for every one.
3. The calm's pixel fields (the haze's layers, cloud and banks, ADR 0248 and 99i3/99j) were
   gated by the calm alone, so medium and fast music never had a sand, cloud, fog or haze.

## Decision

### Trail gradation (`TrailGradation`)

One trail level, 0 to 1, per track and step: the lean toward trails from the calm (0.8 at
full calm, 0.1 at none), plus the track's seeded appetite (`2 * (appetite - 0.5)` levels),
the trail wanderer and the panel's Trail Bias. Music that isn't calm is held under 0.55, so
its trails stay thin. From the level come, as multipliers on the panel's values:

- the trails' light (`weight`, a smoothstep over levels 0.12 to 0.4, so a low level is none),
- the trailing share, the length (`Slow trail length`), the dark share,
- the speed the trails end at (`Trails end at speed`), lifted up to 9 times where the music
  isn't calm so a fast flock can leave a trail,
- the tails' fade (`Tails fade when full`).

`Ambience` applies them and carries `trailEndScale`, `tailFadeScale` and `trailLevel` in its
frame; the renderer multiplies the trail speed and the tail fade by them. Trail Variety blends
each multiplier to 1 (the old split, the panel's values as they are): at 0 a calm track has
full trails and a fast track none. Calm tracks, over 200 seeds, have none about one in six
and full trails in the majority; fast ones have some trails about one in four.

### Ambient variety (`AmbientVariety`)

Each track's seed draws a push (the haze's steer and the sphere's widening), a pull (the
formations' pull and the banks), a spread added to the director's, a pace multiplier and a
looseness of formations, each within a few tenths of an octave of neutral. Calm Variety scales
them from neutral (0) to full (1). They ease in over 20 seconds on a track change, and apply
only as the calm gate opens: push and pull are blended toward neutral by the larger of the
gate and a field takeover's weight, spread and pace by the gate. The formation pull's old
clamp at 1.3 is gone, since with the pull it flattened the top of calm tracks' range. `LookDirector` multiplies a calm track's formation weights by the
looseness: ribbons, field, sheets and shells for a loose track, vortex, rings, mirror and
takeover for a tight one.

### Field takeovers (`FieldTakeover`)

On a phrase's downbeat, medium and fast music (not calm, drive over 0.25, not idle) may start a
sand, cloud, fog or haze, with odds of 10 to 30% by drive times the panel's Field Takeovers.
It lasts one to three phrases, ends on a downbeat, and rests two phrases. Its weight eases in
over two beats and out over four, and a change of track eases it out the same way instead of
cutting it. `Ambience.step` takes the frame and lets the weight stand
in for the calm's gate for the haze's push, banks, settling and whitening, and the kind sets
the cloud's share, the banks' strength and scale, the layers and the whiteness: sand holds
the banks tightly, cloud curls, fog whitens, haze balances.

Inside it the beat excites the field, scaled by Field Excitement and the kind's profile:

- each beat pulses the orbs' core light (`FlockRenderer.pulsed`, up to 3 times at the top),
- each kick (and each bar's downbeat, as an accent) starts a parting shock at a random place
  near the center, which pushes the
  particles outward through `FlockEvents.startPart`, the same shock the kicks start at an orb,
- each bar's downbeat starts a burst, `FlockEvents.startShake`, which also loosens (shakes) the
  flock for `burstSeconds`; the takeover's first beat opens with a larger one. A shake is
  skipped while a director or drop burst runs or starts that step, so it never shrinks or
  restarts one (both land on phrase downbeats); only another shake is replaced.

A parting shock and a shake's shock take only a free shock slot or one of the takeover's own,
never a director's, drop's or orb's shock; with none free, they are skipped.

The event cadence (rule 8): no takeover starts, and no bar shakes, on a step with a director's
burst or comet, within `CameraCuts.afterBurstBeats` of a burst, or while the flock gathers for
a planned event (`build` at `CameraCuts.preparing` or more), the moments a camera cut waits out
too (`Director.holdsCadence`). A phrase whose roll wins while the cadence holds starts its
takeover on the phrase's first bar downbeat after the hold lifts, so takeovers keep their
rate: without that, hard music lost the takeovers that land on a burst's downbeat, and the
hard-techno soak's galaxy fell to 0.116 occupancy, under its 0.12; with it, 0.139. The
soak's vortex fired the unclump three times in its 150 s, against the test's two, each a few
seconds after a takeover ended. The takeover wasn't the cause: each came on a phrase's spin
flip, which a takeover's end often meets. The vortex is held together by the orbs' spin (2.2
times the panel's); turning it around stalls the orbit for a second, and the flock falls into
the orbs, to 1% occupancy. A look whose spin is past `Director.spinHeld`, 1.8, flips its flow
instead (`Director.held`); the soak's vortex now fires it once. The spin it's held against is
the larger of the shape's and the look's it changes to (`Director.phraseSpin`): a look change
on the phrase's own downbeat had left the shape still the old look's, so a vortex coming in
there could still get a spin flip. A kick inside a takeover
still parts the field, as the spec asks. A shake whose shock finds no slot still loosens the
flock with its scatter.

A seek ends a takeover: the field goes out over its four beats and the run rests two phrases,
since the music it came in for is gone. A seek back with the map, which puts the beat count
before the takeover's start, ends it the same way. A seek also drops a takeover the cadence
held, and a held takeover starts on its bar only if the music is still one a takeover is for
(not calm, the same gate as the roll's), so music that turned calm meanwhile gets none.

These ride on `Direction.field` (`part`, `shake`, `pulse`), not on `Direction.burst`, so the
director's burst timing, which the plan and its tests count, doesn't change. New tuning values:
`trailVariety`, `trailBias`, `ambientVariety`, `fieldTakeovers`, `fieldExcitement`. The
director leaves these five fixed: each scales how far the director's own draws go (the trail
level's spread, the calm tracks' variety, a takeover's odds and its events' sizes), so moving
them would wander the wanderers.

Every slow-trail value is a panel row the director moves: Slow Trails (share), Slow Trail
Length, Trails End at Speed, Tails Fade When Full, Dark Trails, and from the 2026-12-10 review
Slow Trail Light (a trail's light against its particle's, 0.8, until then a constant) and Slow
Trail Spread (how many octaves shorter the shortest trail is than the longest, 2, the
wanderer moving it by up to three quarters of itself). Each shows its marker through
`Direction.value(of:)`.

## Consequences

- No new GPU pass or shader: the takeover reuses the haze's steer path and the existing
  shock slots. At 1920 by 1080 and 2M particles the passes measured the same before and after
  (hard 8.36 / 7.60 ms, calm 8.68 / 8.56 ms, burst 7.76 / 7.31 ms mean GPU; run to run noise
  is about 0.5 ms).
- `Director.swift` stays under 1,000 lines (955): the three concerns are value types in their
  own files.
- Tests: `TrailGradationTests` (gradation spread, smoothness, bias, variety, ambient variety,
  formation looseness), `FieldTakeoverTests` (timing, rest, calm and quiet gating, the beat's
  excitement, the haze for each kind, a parting shock, the director's takeovers on hard music
  and none on calm), and a GPU readback that a lifted end speed lets a fast flock leave a trail.
- The existing ambience tests that assume the old split (a hard signal has no trail, the
  slow values' ranges) set Trail Variety, Calm Variety or Field Takeovers to 0.
- The panel's live markers for the trail rows follow `Direction.value(of:)`: the panel's value
  times the track's grade and the wanderer, kept on the slider. `Direction` starts with the
  panel's values for them, so a frame with no director shows none moved. The renderer reads the
  panel's Trails End at Speed itself and multiplies the grade once. The start-from-the-panel
  test sets Trail Variety to 0, since at 1 the rows start at the track's grade by design.
- Trail Bias moves the level only through the gradation, so at Trail Variety 0 (the old split)
  it does nothing; its help text says so.

## 99r2 Amendment (2026-12-10)

- **`Tune.darkTrails` default changed from `0.35` to `0`:** black trails drawn over lighter
  regions created harsh dark smudges; the shader/uniform path stays intact for manual panel
  control, and `LightCeilingTests.darkTrailsCutBlackLinesIntoAFullFrame` remains tested.
- **HDR blowout control without dark trails (`Tune.whiteCeiling` default `0.15` to `0.10`):**
  `toneFragment` compresses stacked slow-trail RGB values above `0.5` toward `1.25` before
  adding to `sampled`, and applies a soft highlight roll-off above `knee` toward
  `min(headroom, knee + 2)` (`FlockRenderer.highlightRoom`), leaving SDR `headroom == 1` and
  sub-knee EDR unchanged while preventing 4×–16× white slabs. The roll-off (`rolledOff`) has
  slope 1 at the knee; a softness of up to 2.2, from the first version, made it 1/2.2 there,
  so on an HDR screen highlights flattened at SDR white and gradients banded. The cap alone
  holds the highlights back.
- **High-energy trails restraint & gestural gating (`TrailGradation.Moment`):** high-energy
  driving music keeps `drivingLean = -0.35`, `drivingMost = 0.18`, tight share, and short
  trail length (`lengthBase = 0.25`) so energetic beats stay crisp instead of blurry or swirly.
  An eased `gestural` gate (2.5 s rise, 1.2 s fall) detects slow/gestural passages (breakdowns,
  intros/outros, `drive < 0.35`, active piano, or low onset density) and lifts the trail ceiling
  to `0.52`, clearing swiftly when driving energy returns.

## 99t6 Amendment: HDR accents on their own curve (2026-12-12)

The cap above holds every pixel past the knee under `knee + highlightRoom` (3 from headroom
1.45 up), whatever the screen's headroom, so hits and lightning bunched up at the same top as
the dense flock. The cap is meant for large areas of peak white, not for small bright accents.

- **What counts as an accent.** The accents the owner sees are the particles' own light: a
  beat hit, a burst's or comet's shell, chain lightning, the swarm's waves and blasts. Each of
  them raises `struck`, which the steer pass keeps in the lights' alpha, and multiplies the
  particle's light by `1 + hits.z * struck`. The draw passes read that alpha and give each
  particle an accent share, `hits.z * struck / (1 + hits.z * struck)`. Comets' head glow and
  the piano notes' glow multiply the light too, but nothing keeps them, so they stay with the
  mass. Lightning's own recolor (`boltLight`) falls under `struck`, which a bolt sets at least
  to its flash. The orbs' cores, halos and rings (a diagnostic, off by default) go on the same
  curve, so one rule covers both.
- **Carried in the scene's alpha (option b, not a).** Leaving hits with the mass (option a)
  would have changed nothing in the default picture: the tone pass draws orbs only with "Draw
  the orbs" on, and with it off `orbLight` is 0. The particle's accent light reaches the last
  pass in the scene's alpha instead, which nothing read: the tone pass took `.rgb` of the scene
  and the tiles, the slow trails have their own texture and planes, and the clip, still and
  corpus readbacks read the tone pass's target. The hardware paths' fragments wrote 1 there,
  an overdraw count. A line or sprite fragment now writes `accentOf`: the accent share times
  its color's mean channel. In the tiles a particle's line carries its share in its alpha,
  `1 + share` for a line and `spriteAlpha + share` for a sprite. The tile raster adds `share`
  times the mean of each pixel's add into a fourth threadgroup plane and writes that plane to
  the scene's alpha, so the takeover's sprites carry it too. Under additive blending the alpha
  is a sum: the pixel's accent light, in the same units as its color, not a share. The tone
  pass divides it by the pixel's mean channel for the pixel's share, so a struck particle over
  a dense unstruck mass gets only its own part of the pixel. The scene is `rgba16Float`, which
  holds up to 65504 and doesn't clamp; the tiles add in 32-bit fixed point as the color does.
  A trailing scene (Trails on) fades the alpha with the color, by the same blend color.
- **The split.** In the tone pass the flock's light (the pixel less its accent share, plus the
  slow trails) rolls off toward `highlightRoom` as before. The accent part is added after it on
  a curve of its own (`accented`): unchanged up to `accentShoulder` (0.5) under the accent's
  peak, or from the knee or the flock's own level if higher, then a curve with slope 1 there
  that nears the peak. The tint ramp (ADR 0258) still sees the flock's and the accents' light
  stacked, and each keeps its share of the result, so an orb's or a hit's hue doesn't change
  with the headroom.
- **The peak's unit: the headroom less a margin.** The peak is `Accent margin` (a new Scene
  tune, 0 to 4, start 0.1) under the headroom, never under `knee + highlightRoom`, never past
  the headroom. A share of the headroom would change nothing at ordinary brightness: an XDR
  screen at its 500-nit setting reads about 3.2, and 0.75 of that is under the old cap of 3.
  The director leaves the margin where the panel has it, since it is a limit of the screen,
  not a look. It reaches the shader in `raster.z`, which was free, so the uniforms didn't grow.
  The second tone works out the peak from its own headroom, since the shader does it from
  `tone.x`.
- **The numbers, with the knee at 1 and the margin at 0.1.** The flock's light is
  unchanged: 3 maps to 2.26, 6 to 2.84, and nothing passes 3. At headroom 3.2 the accents'
  peak is 3.1, drawn as bright as they are up to 2.6: a lone accent of 3 maps to 2.88, of 4 to
  3.07, of 8 to 3.10. A hit of 6 over a mass of 2 maps to 3.10. At headroom 8 the peak is 7.9,
  unchanged up to 7.4: an accent of 3 stays 3, of 4 stays 4, of 8 maps to 7.75, and a hit of 6
  over a mass of 2 maps to 7.67. At 3.2 the room past the flock's cap is 0.1, so an accent
  stands out there by being drawn as bright as it is up to 2.6, where the mass is already
  bending at 1. Below a headroom of about 3.1 the accents' peak equals the flock's cap,
  because both are the headroom itself, so on a screen at high brightness there is no
  difference in peak to see, and the frame draws without the accents (below). The tile path stores a line's share in a half, so a hit under
  about 0.0005 of a particle's light carries no accent there.
- **Bright area.** A hit across the whole flock would otherwise put the whole flock near the
  accent's peak. Where a pixel holds accent light, the tone pass reads the accent light at
  eight points `accentReach` (2% of the frame's height) away, at fixed offsets. Each point is
  a linear sample at a pixel corner, the mean of four pixels; points off the frame, or off the
  scene where the lens bends them, don't count, so a hit is held at the frame's edge as
  inside it. Where their mean is 0.3 to 0.6 of the pixel's own
  accent light (`accentHeld`), the peak eases down to the flock's cap and the curve's start to
  the knee: the hit goes back on the mass's curve. A line of lightning, a filament narrower
  than the reach or a few struck particles light two of the eight points at most and keep
  the accent's peak. The rim of a whole-flock hit, where half the points fall outside the
  flock, is held in part. This is a limit by the area around the pixel, not by the accent's
  share of the pixel's light, which is as high inside a whole-flock hit as at one struck
  particle. It is local and in the same frame, so it needs no count read back a frame late.
  Measured on a dense test flock with every particle struck, 6% of its lit pixels pass the
  flock's cap at headroom 3.2 and 9% at 8, against 86% and 89% without the hold. In the
  corpus, at Louder's drop burst at 2M particles, the flock breaks into shards narrower than
  the reach: their cores pass the cap, 1.6% of the frame at headroom 8, as many small spots,
  not one slab. The room that follows the frame's bright area (`maxHighlightRoom`) is not
  built.
- **Cost.** Per particle: the accent share (a multiply, an add, a divide) in `streakOf`,
  `spriteLine` and `spriteVertex`, and one more half varying. Per tile pixel: one more
  threadgroup plane (16 KB a tile instead of 12), cleared and read, and one atomic where a
  struck line crosses it. In the tone pass, for a pixel holding accent light: eight bilinear
  samples of each drawn texture, a divide and one `exp`; other pixels pay a compare. Timed by
  the lane on `mbp2021` at 3456 wide, it cost 0.6 to 1.3 ms a frame whatever the frame held,
  and took the zoom over budget. That is paid only where the screen has room for the
  accents (below).

### The owner's decision (2026-12-12)

The owner, after the per-pixel and per-tile versions: "i do want the hdr accents for displays
that support hdr, and we'll continue trying to keep the frame under budget in other ways". The
per-pixel version above lands, for screens with room for it, and costs nothing elsewhere.

- **Only where there is room.** The accents' code sits behind a preprocessor macro,
  `DRAW_ACCENTS`, and the shaders are compiled twice, without it and with it; the draw,
  sprite and tone pipelines and the particles' tile bin and raster are made from each. Without it the code is the code from before the accents: the share is
  0, the vertex outputs have no accent, the fragments write 1 to the alpha, the raster
  declares three planes (12 KB a tile, which `TiledSpriteTests` reads from the pipeline), and
  the tone pass keeps its old body and its read-only tile texture. Function constants were
  tried first and refused: the runtime's specialization compiled even the code without the
  accents differently, so the lane's frames at headroom 1 no longer matched the tip's digests
  to the bit; with the macro, the burst, takeover, lightning and zoom frames at 2M and 3456
  wide match them (`VISUALIZER_PERF_PICTURE`, `VISUALIZER_PERF_HEADROOM=1`). A frame uses the
  accents' pipelines only where `FlockRenderer.hasAccentRoom` finds the accents' peak over
  the flock's cap, past a headroom of the knee plus `highlightRoom` plus the margin, about 3.1,
  for the screen's tone pass or a clip's second tone; the second tone picks its own tone
  pipeline. An SDR screen, a screen with HDR off, and an XDR screen at high brightness draw
  with the other pipelines, so on them the frame and its cost are what they were before the
  accents. The 2015 MacBook Pro on macOS 12 never reaches that headroom and runs those whole.
- **Compiled only when wanted.** `FlockPipelines` compiles the plain library at launch.
  The second compile, about 0.9 s on the M5 Max uncached, and its five pipelines wait for
  the first frame with room for the accents, on the screen or for a clip's second tone, and
  run on a queue of their own (`FlockAccentPipelines`); frames draw with the plain pipelines
  until they're ready, then switch at a frame's start, which the ease below makes invisible.
  If they don't compile, that is logged once and the frames stay plain. So an SDR screen and
  the 2015 MacBook Pro on macOS 12 pay nothing, not even at launch (`LightCeilingTests`
  draws a run at headroom 1 with a fresh `FlockPipelines` and finds the compile never
  asked). A run that draws the accents from its first frame, a clip's or a test's, waits for
  them first. Compiling both at launch side by side, each waiting on a semaphore, had
  deadlocked the test run when many renderers were made at once; nothing waits on this one
  but a test, through an async call.
- **No jump at the switch.** In the accents' pipelines the split onto their own curve eases
  in over the first 0.1 of room past the cap (`accentEase`), so where the switch happens both
  pipelines draw the same picture; at no room the accents' tone pass is the old one to the
  bit. Under the knee the two curves are the same line, so a change of headroom across the
  switch (HDR turned on, the window moved to an XDR screen, the brightness turned down) moves
  no pixel there beyond what the headroom itself moves (`LightCeilingTests`). With Trails on,
  the scene the frame keeps holds the plain pipelines' alpha, 1 a particle, from the frames
  before a switch, which the accents' tone pass read as accent light until it faded: the
  bright-area hold kept most of it on the flock's curve, but the kept flock's brightest
  pixels rose by up to 0.19. So the first frame with the accents after frames without fades
  the scene with a pipeline that also clears its alpha, made with the accents' others, and is
  then the frame of a run that had the accents all along, to the bit. Treating that frame as
  holding nothing would have dropped the trail for a frame, a jump of its own; the plain
  path only remembers whether the last frame drew the accents.
- **The negative margin that turned the accents off for a test is gone**: a frame with no room
  is the path without them.
- **The per-tile versions, refused.** A share per tile (`LineTiles.means`, one texel a tile,
  the scan's mean of each tile's struck lines) cost about 0.2 ms a frame on `mbp2021` and
  showed nothing: the tile's mean dilutes a hit among the tile's other lines, and the
  bright-area hold, which compared a tile with its neighbors, caught every tile of Louder's
  drop burst, whose shards fill a tile's neighbors. At headroom 8 no pixel passed the flock's
  cap; without the hold the brightest was 5.6 and 0.07% of the frame passed it, against 1.6%
  drawn per pixel. A fourth plane only for the tiles a struck line falls in
  (`tileRasterAccents` over a list of marked tiles) cost the lane's rows 0.35 to 0.75 ms on the
  M1 scaled from this Mac, since the lane's rows, Louder's build and its drop mark 52 to 100%
  of the tiles. Neither reads as the owner wants; the per-pixel version does.
