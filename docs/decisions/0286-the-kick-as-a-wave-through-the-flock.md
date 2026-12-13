# 0286. The kick as a wave through the flock

- **Date:** 2026-12-12
- **Status:** accepted; moving where the flock is drawn, and the two rejections of moving the
  particles, are superseded by [0292](0292-the-kick-as-forces.md): the wave and the thump are
  forces in the steer pass (rule 17)

## Context

Phase 99, item 10, slice 1. Slice 0 (`HitStills`, `HitResponse`) measured the picture's answer to
each drum hit on a generated kick, snare and hat track at 120 BPM:

- The pulse is on the grid. With the beat clock locked, the low onset the levers read is a pulse on
  every beat of the clock (`Director`'s `beatKick`), so a kick on the and of 3 read 0.00 with every
  lever on, and a snare on 2 and 4 moved the kick's levers as much as a kick did.
- The picture's change peaks one frame after a hit: the response is not late.
- With all levers on, 57% of on-beat kicks read against a null of 38%, carried by the camera cuts,
  the thump, the pump and the punch. The orbs' shells, ripples, excitation waves and chain
  lightning added nothing measurable.

The drum tracker (ADR 0261) tells a kick from a snare and nothing in the picture read it. Every kick
force was a thin shell from an orb, which the owner reads as one part moving apart from the rest
(the fourteenth note).

## Decision

**One heard kick for the wave and the kick's levers.** `HeardKick` (Choreography) decides whether a
kick sounded: a kick the tracker reports at `DrumReading.heard` with a low onset within 30 ms of
it, wherever it falls in the bar. A kick read again by a frame with no new samples is the same kick
(`DrumTracker.refractorySeconds`). While the tracker has heard a kick within 2 beats, only a heard
kick fires, so a snare on the beat fires nothing. Otherwise (no drums, or kicks it can't find) the
grid pulse fires as before: a beat of the locked clock with a kick heard, or unlocked the low onset
itself. Two things follow that one decision:

- The kick's wave starts on it.
- The director's low pulse (`Direction.lowOnset`, its `beatKick`), which the light pump, the camera
  punch and the thump read through the low orb's eased onset, fires on it. While kicks are heard
  the pulse is set on each heard kick, with the clock locked or not, and on nothing else. With no
  kick heard it is today's, bit for bit: set on the grid's `kicked` beats, and passed on only with
  the clock locked (unlocked, the raw low onset leads). So tracks without drums, and a sequenced
  bass the tracker doesn't call kicks, are unchanged. The orbs' low shells and the shapes' low
  pump read the same pulse and follow it too. ADR 0248's caps on the pump (`pumpMost`), the punch
  and the thump are unchanged; only the moment they fire moved.

The camera cuts keep the grid: they are the director's shot decisions, on beats and bars.

**Its size follows the music.** The size is Kick Wave times the director's `kick` (the drive to the
1.5, times 0.6 to 1.2 by hardness, times one less 0.8 of the calm), at most 1. On the generated
track a hard kick is about 0.6 at the default 0.8; calm music gives nearly none. It is times one
less the share a takeover, a macro-event, a field or a drop's closing move holds, as the drop's
lead-in is (`stepLeadIn`), and none starts on a burst or comet or within
`CameraCuts.afterBurstBeats` of a burst (rule 8). The panel's value itself carries no marker: like
Kick Hardness, it is scaled inside by `direction.kick`. A marker of the scaled size would start
away from the panel's value and jump with the give-way, against rule 4's checks
(`DirectorTests.driftedValuesStayInTheirRangesAndNeverJump`).

**Shock plumbing.** A wave is a shock whose `shape.w` holds its speed, from the flock's center
jittered by `eventAim`. It takes a free slot or a wave's own, never another shock's (rule 3). The
orbs' low shells shrink by Kick Wave's share, so the two answers don't stack. The steer pass skips
it as a shock; the renderer passes the youngest four waves to both passes in
`FlockUniforms.kickWaves` (a wave crosses the flock in about a second, and at 175 BPM four kicks
fall in one).

**It moves where the flock is drawn, in ahead of the front and out behind.** Each particle is
drawn moved toward or away from the wave's start by `-a · x · exp(-x²)`, x its distance from the
front in Kick Wave Widths (0.4 radii): in ahead of the front, out behind it, so the band at the
front is drawn compressed and the profile integrates to zero across it. The largest move is
`0.2 × size` radii, about 12% of the radius on a hard kick and 8% on the generated off-beat
kick, and the slope is capped at 0.85 (`FlockEvents.waveFold`) so no particle is drawn past
another. The move rises from 0 as `1 - exp(-front / (0.5 width))`, so the core draws in at the
kick (within about 100 ms) and nothing jumps when a wave starts. The front moves out at Kick Wave
Speed, 2 radii a second, to 1.4 radii: about half a second to cross the body, still travelling at
the next eighth note and through the body before the next kick at 120 BPM. The move is applied
where the thump is, in `streakOf`, `spriteVertex` and `spriteLine` (`FlockWaveShaders.waveShift`),
to the streak's head and tail alike.

Rejected: moving the particles themselves. The first build added the displacement's change to the
position past the speed limit, a Gaussian out and back. It pushed only outward at any moment, and
hard techno's rings framed 0.300 against `FlockRendererTests`' bound of 0.3 (0.284 with no wave).
The odd profile above, moved in the simulation and read at each particle's start (a Newton
inversion, so every particle ends where it started), still framed 0.310: the flock's forces answer
any move of the particles (a ring's pull drives a moved particle back, and it keeps that speed after
the front has passed), which loosens the form. Moved where it is drawn, nothing answers it, and the
rings frame 0.293. The thump already moves the drawn flock this way.

Rejected: an acceleration, as a shock's. With the hard speed limit on (Soft Speed Limits is off by
default) the velocity is clipped to the top speed, so a push the size of the bulk's own speed is
mostly lost.

**The band it compresses glows.** The steer pass raises each particle's `glow` (the comets' and
the piano notes' unkept light: `× (1 + glow)` and a quarter of it toward white) to
`1.2 × size × max(slope, 0)`, the move's slope across the front where it compresses
(`FlockWaveShaders.waveGlow`). It keeps no hit, so the light is only where the band is, and it
doesn't raise the top speed. On a hard kick the band's particles are about 1.7 times as bright and
drawn about 3 times as dense at the crest. The band is a shell about a quarter of the radius
deep, so it lights a share of the flock, not the frame: at mid radius about a sixth of a uniform
body is in it, at most (near the rim) about 0.4, which keeps the frame's change from the glow near
a fifth at a hard kick, under the quarter of the frame's light ADR 0248 allows a beat. The pump
fires on the same kick; the two together were not measured against that cap.

**Values.** `kickWave` 0 to 1, default 0.8; `kickWaveSpeed` 1 to 8 radii a second, 2;
`kickWaveWidth` 0.1 to 1 radii, 0.4. Kick Wave is scaled by the director's kick. Speed and
width stay at the panel's: they are the wave's shape, the size already follows the music, and a
wander would make the same kick look different from bar to bar; item 10's retune (slice 6) sets
them from clips.

## Consequences

- At Kick Wave 0 no wave starts, the shells' scale is times 1, every slot of `kickWaves` is 0, so
  the drawn move adds 0 and the glow starts at 0 as before. With no kick heard the low pulse is the
  old code path unchanged.
- Hard techno's rings (`FlockRendererTests.hardTechnoStaysTightWithoutCollapsing`, 250k particles,
  150 s) frame 0.293 at the defaults, under the bound of 0.3 (0.284 with Kick Wave at 0; the rest
  is the low shells' share given to the wave).
- Tests: `HeardKickTests` (an off-grid tracker kick fires, a snare doesn't, an unsure tracker falls
  back to the grid pulse; the low pulse fires on an off-beat heard kick, not on a snare on beat 2
  while kicks are heard, and is the grid's with none heard; the size follows the kick; a wave takes
  only a free slot or a wave's and never steepens past the fold) and
  `FlockEventsTests.aHeardKicksWaveLightsTheBandAtItsFront`, through the director, the renderer's
  events, the uniforms both passes read and the kernel.
- `HitStills` counts where the waves and the low pulses fired. One round, at 300k particles
  (slice 0's rows and the first build's beside this round's):

  | lever | kick | off-beat kick | snare | null | kick resp |
  |---|---|---|---|---|---|
  | all on, slice 0 | 0.57 | 0.00 | 0.93 | 0.38 | 2.13 |
  | all on, first build | 0.50 | 0.00 | 0.93 | 0.36 | 1.54 |
  | all on, this round | 0.71 | 0.43 | 0.81 | 0.31 | 2.00 |
  | all off | 0.29 | 0.00 | 0.56 | 0.19 | 1.07 |
  | light pump alone | 0.29 | 0.00 | 0.56 | 0.19 | 1.02 |
  | camera punch alone | 0.33 | 0.00 | 0.70 | 0.24 | 1.27 |
  | thump alone | 0.45 | 0.00 | 0.70 | 0.29 | 1.39 |
  | kick wave alone, first build | 0.21 | 0.00 | 0.48 | 0.14 | 1.10 |
  | kick wave alone, this round | 0.05 | 0.00 | 0.44 | 0.12 | 1.01 |

  With every lever on, kicks read 40 points over their null and the off-beat kick reads 0.43, from
  0. The snare falls from 0.93 to 0.81; the camera cuts alone, still on the grid, read 0.81 on it.
  No lever alone reads the off-beat kick: it lands a quarter beat after the kick on 3, whose answer
  is still in the measure's quiet. The wave alone reads less than nothing: its move lasts half a
  second, not the measure's 100 ms, and raises the quiet's median it is measured against (0.0040
  against 0.0023 all off), so `MotionCurve`'s peaks don't judge it; the stills do. Of 53 waves and
  53 low pulses after the settle, 41 fired on kicks (13 of them off-beat), 12 on snares (the
  tracker's error, below) and none on hats or between hits.
- On the generated track's strip (12 frames, 150 ms) the core brightens and densens from the kick
  on and the inner ridges thicken, spreading outward; the front is a third of the way out at the
  strip's end, so no band can yet be seen crossing the body.
- On Daft Punk's "One More Time" (the kick at 61.95 s, 12 frames) the levers-on and levers-off rows
  look alike: the body is a saturated red cloud whose core is already at the top of the tone
  curve, and neither a band nor a brighter core can be told from the off rows. The wave does not
  read there.
- The tracker calls the snare on 2 a kick every other bar on the generated track (53 kick readings
  for 42 kicks), and the wave and the low pulse fire there: the snare's figure moves with the
  tracker's errors, not the picture's.
- The wave changes no director draw and no simulated position, so seed-pinned director tests are
  unaffected.
- The steer kernel and the three draw paths changed, so the soak runs on `mbp2021` before landing.
