# 0286. The kick as a wave through the flock

- **Date:** 2026-12-12
- **Status:** accepted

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

**A wave on each heard kick.** `KickWave` (Choreography) starts a wave on each kick the tracker
reports at `DrumReading.heard` with a low onset within 30 ms of it, wherever it falls in the bar.
A kick read again by a frame with no new samples is the same kick (`DrumTracker.refractorySeconds`).
While kicks are heard, the grid pulse starts nothing, so a snare on the beat starts no wave. Where
the tracker has heard no kick for 2 beats (no drums, or kicks it can't find), the wave follows the
grid pulse the other beat levers follow: a beat of the locked clock with a kick heard, or unlocked
the low onset itself.

**Its size follows the music.** The size is Kick Wave times the director's `kick` (the drive to the
1.5, times 0.6 to 1.2 by hardness, times one less 0.8 of the calm), at most 1. On the generated
track, a hard kick is about 0.46 and the off-beat kick about 0.29 at the default 0.6; calm music
gives nearly none. It is times one less the share a takeover, a macro-event, a field or a drop's
closing move holds, as the drop's lead-in is (`stepLeadIn`), and none starts on a burst or comet or
within `CameraCuts.afterBurstBeats` of a burst (rule 8). The panel's value itself carries no
marker: like Kick Hardness, it is scaled inside by `direction.kick`. A marker of the scaled size
would start away from the panel's value and jump with the give-way, against rule 4's checks
(`DirectorTests.driftedValuesStayInTheirRangesAndNeverJump`).

**Shock plumbing, no new uniform.** A wave is a shock flagged in its unused `shape.w`, from the
flock's centre jittered by `eventAim`. It takes a free slot or a wave's own, never another shock's
(rule 3). The orbs' low shells shrink by Kick Wave's share, so the two answers don't stack.

**It moves the particles, not their speed.** The front's displacement is `0.15 × size` radii times
a Gaussian of the distance from the front over its width (Kick Wave Width, 0.4 radii), moving out
at Kick Wave Speed (3.5 radii a second) to 1.4 radii. `steerParticles` adds the change of that
displacement to the position after the speed limit (`FlockWaveShaders.waveCarry`). A particle goes
out as the front arrives and back as it leaves, so a shell of compression crosses the body and
releases behind it with no drift, and the light, which follows density, follows it. Within a width
of the start the carry fades in, so the centre doesn't empty. A hard kick carries the flock about
7% of its radius, a mid kick 3 to 4%.

Rejected: an acceleration, as a shock's. With the hard speed limit on (Soft Speed Limits is off by
default) the velocity is clipped to the top speed, so a push the size of the bulk's own speed is
mostly lost; the hit's raised top speed would make it depend on the light share.

Rejected: starting the front two widths inside its start, so every particle starts at rest. The
front then reached the centre 230 ms after the kick and the middle of the body after 400 ms, past
the 100 ms the plan allows. It starts at the centre.

**A modest light.** A wave lights what it passes at 0.12 of a shock's share, which also raises the
hit's top speed a little. A wave crosses the whole body, and a beat may not move more than a
quarter of the frame's light (ADR 0248).

**Values.** `kickWave` 0 to 1, default 0.6; `kickWaveSpeed` 1 to 8 radii a second, 3.5;
`kickWaveWidth` 0.1 to 1 radii, 0.4. Kick Wave is scaled by the director's kick. Speed and
width stay at the panel's: they are the wave's shape, the size already follows the music, and a
wander would make the same kick look different from bar to bar; item 10's retune (slice 6) sets
them from clips.

## Consequences

- At Kick Wave 0 no wave starts, the shells' scale is times 1 and the kernel's branch is never
  taken. Checked against the sources before the change: the positions of 16,384 particles after 400
  directed frames with heard kicks, each frame waited on (the occupancy read back otherwise lands
  on a frame that depends on GPU timing), hashed the same bit for bit.
- Tests: `KickWaveTests` (an off-grid tracker kick starts one, a snare doesn't, an unsure tracker
  falls back to the grid pulse, the size follows the kick, a wave takes only a free slot or a
  wave's) and `FlockEventsTests.aHeardKicksWaveCarriesTheFlockOutward`, through the director,
  the renderer's events and the kernel: the particles at the front move out by the wave's depth
  (0.027 at size 0.18, against 0.0006 with the kernel's carry removed).
- `HitStills` gains a "kick wave alone" lever. One round, at 300k particles (the rows of the other
  levers are at Kick Wave 0, so they are slice 0's to the run's noise):

  | lever | kick | off-beat kick | snare | null | kick resp |
  |---|---|---|---|---|---|
  | all on, slice 0 | 0.57 | 0.00 | 0.93 | 0.38 | 2.13 |
  | all on, with the wave | 0.50 | 0.00 | 0.93 | 0.36 | 1.54 |
  | all off | 0.29 | 0.00 | 0.56 | 0.19 | 1.09 |
  | kick wave alone | 0.21 | 0.00 | 0.48 | 0.14 | 1.10 |

  The wave fires where it should (on the off-beat kick too, size 0.29), but `MotionCurve`'s
  luminance grid barely sees it: a diffuse cloud carried 4 to 7% of its radius changes little light
  per cell, and the off-beat kick still reads 0. The strip shows the body's inner lit ridges
  sharpening from about +33 to +100 ms after the kick and softening after; no front can be seen
  crossing the body. The tracker also calls the snare on 2 a kick every other bar on the generated
  track, and the wave fires there: the snare's figure moves with the tracker's errors, not the
  picture's.
- The kick-keyed levers (pump, punch, thump, cuts) still follow the grid pulse; moving them to the
  tracker's kicks is a later slice's question.
- The wave changes no director draw, only the steer pass, so seed-pinned director tests are
  unaffected.
- The steer kernel changed, so the soak runs on `mbp2021` before landing.
