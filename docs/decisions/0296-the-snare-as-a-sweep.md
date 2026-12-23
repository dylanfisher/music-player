# 0296. The snare as a sweep, and a snare that is no kick

- **Date:** 2026-12-12
- **Status:** accepted; its sweep superseded by ADR 0356's shear

## Context

Phase 99, item 10, slice 2. The kick has its own answer in the picture, a wave and a thump that
push the flock in the steer pass (ADR 0286, ADR 0292), but the snare had none: nothing read the
drums tracker's snare, and its only trace was a mid onset's shell from an orb, which a voice or a
guitar fires as well. Worse, the tracker called a snare a kick: on `HitStills`' generated bar,
12 of the 53 kick waves fired on snares, so the kick's answer landed on beats 2 and 4.

## Decision

**A snare struck alone is no kick.** `DrumTracker.shapeOfAKick` let a low rise through when the
snare's noise (2 to 8 kHz) gained at least twice what the harmonics (300 Hz to 1 kHz) gained, a
rule meant for a snare landing with a kick, whose noise lifts the harmonics too. A snare struck
alone reaches into the kick's band as well (its body and its noise both leak below 150 Hz), so
the rule passed it. It now also needs the lows to gain more than the snare's body above them
(the kick's top bin to 600 Hz): on the generated bar a snare's body gains 1.1 to 4 times what the
lows do, a kick's 0.3 to 0.7 times. No threshold or trust changed.

**A heard snare** (`HeardSnare`) is a tracker snare at `DrumReading.heard`, read once (the
tracker's own wait between snares), and nothing else: not a grid beat, not a mid onset alone.
Each sweeps the other way from the last, so a backbeat snaps the flock up and back down. Its size
is Snare Twist times the director's kick (`KickWave.size`), so it is large on hard music and
near nothing on calm, given way to a takeover, a macro-event, a field or a drop's move, and none
within `CameraCuts.afterBurstBeats` of a burst or comet (rule 8), as the kick's wave is. The
director puts it, signed, in `Direction.snareTwist`.

**The sweep is a force** (`SnareSweep`, `snareSweep` in the steer pass; rule 17). A thin flat
front, a plane facing across the frame, crosses the whole flock from one side of the frame to the
other, and shoves what it passes along the frame's up at a speed `K · exp(-x²)`, x a particle's
distance ahead of the front in widths and `K = shift · pace / √π`, so a free particle moves
`shift` in all and ends at the speed it had: the flock's own forces bring it back, not an opposite
push. The acceleration is the exact change of that speed, the front's passing and its rise from 0
at its start together. It starts 0.7 radii from the center, inside the flock's edge where its bulk
begins, so the line is seen at the snare (a start at the edge first showed 70 ms late), and since
the push rises from 0 there nothing jumps at the snare. The front's way is the camera's right and
the shove's its up, read each frame and both signed by the snare's sense, so the front is always
seen side on, a line, and each snare crosses the other way and shoves the other way: a backbeat
snaps the flock up, then down. A narrow line of light rides the front, half the push's width, a
glow it keeps no hit of. Like the kick's pushes it raises a particle's top speed by the speed it
adds, times Snare Speed Allowance, only while it acts.

A first try (slice 2's first round) turned what two fronts passed about the formations' axis by
0.15 radians. It did not read: a turn about a form's own axis is invisible on any round form, the
sphere, the rings, the mirror, and at sheet size the snare's frames could not be told from the
kick's or from Snare Twist 0. The sweep is built to be seen: a line across the frame and a shift
along it, where the kick is a ring growing out from the center.

Against the kick's wave, so the two read apart at a glance, a crack where the kick is a thump: a
plane where the kick's is a spherical shell; a shove across the frame where the kick pushes out;
7 radii a second where the kick's wave is 2, 0.25 radii wide where it is 0.4, so it passes a
particle in about five frames where the wave takes a third of a second; 0.5 radii at size 1
where the kick carries 0.2; and a line of light 6 bright at size 1, half as wide as the push,
where the kick's glow is 1.2 across its band. On the generated bar the sweeps' median size is
0.56 and the waves' 0.38. One sweep runs at a time and a snare during one starts none, since
replacing it would end its force in a frame (rule 4); a sweep is over in under a third of a
second (2.2 radii at 7 a second), so a backbeat's snares, two beats apart, start theirs up to
380 BPM, and only a roll's are skipped.

**Three uniform lanes**, at the end of `FlockUniforms`: `snare` (the shift times Snare Twist Push,
the front's distance from the center along its travel, its light, the allowance), `snareTravel` and
`snareShove` (the camera's right and up, signed). The front's speed, width, start and narrowing are
constants in the shader's source. `theUniformsHaveNoPadding` grows by 48 bytes.

**Values** (rule 7), each with its panel row, help, marker and ADR 0267 row:

| value | range | default | driven by |
|---|---|---|---|
| Snare Twist | 0–1 | 0.8 | the heard snare, times the director's kick, as Kick Wave |
| Snare Twist Push | 0–4× | 1 | `ParameterOrchestrator`: calm 0.55–1.05×, hard 0.8–1.45×, build +0.12, drop +0.25, break −0.2, 104 s wander |
| Snare Speed Allowance | 0–1 | 1 | `ParameterOrchestrator`: calm 0.6–1×, hard 0.85–1×, break −0.2, 126 s wander |

The specs are appended last, so every older value keeps its seeded phase. **The fronts' speed and
width stay fixed**, as the kick's do (ADR 0292): the shove's speed grows with their ratio, so
directing either would move how hard the sweep shoves as well as its shape. The panel's names
keep "twist" from the first try; they are the snare's.

**The measure** (`HitStills`) gains the snare: sweeps counted where they land, a lever of its
own, strips around a snare (`VISUALIZER_HIT_KIND`), a table of a corpus track's first seconds
from the trackers' hits (`VISUALIZER_HIT_SECONDS`), and each table read in a wider window,
−30 to +250 ms, beside the measure's −30 to +100 ms: a force builds over frames, and the fronts
of both drums take 150 to 250 ms to cross the flock's bulk. The measure's own window and the
corpus run's figures are unchanged. The generated bar moves into `Fixtures` (`HitBar`), which
`HitStills` and the tracker's test both read.

## Consequences

- At Snare Twist 0 no sweep starts, the lane is 0, and the steer pass adds exactly 0: the flock
  moves bit for bit as with no snare heard (`FlockEventsTests`). On the generated bar the row
  with Snare Twist 0 reads the tip's figures exactly (kick 0.45, off-beat kick 0.00, snare 0.78,
  null 0.29).
- The tracker's fix changes which kicks the director hears on any music with a snare, so the
  kick's wave and low pulse no longer fire on a lone snare; a seed-pinned test that reads them
  may move.
- The steer kernel changed: the soak runs on `mbp2021` before landing.
- Measured figures are in plan item 10's Result for slice 2.

## Amendment, 2026-12-22: a snare with a loud low body (plan entry 17)

A snare whose body is loud and has few harmonics passed by the first half of the rule, that the
harmonics gain under a tenth of what the lows do, which never asked about the body. Now, while a
snare's burst has risen within `ringHops`, the lows must gain more than the body there too. Stored
maps' drums change, so `SongMapStore.analysisRevision` is 13.

Share of hits read as kicks, on generated drums, eight snares a row and no bass:

| body | before | after |
|---|---|---|
| 170 Hz | 0.85 | 0.19 |
| 190 Hz | 0.60 | 0.00 |
| 150 Hz falling from 210 | 0.29 | 0.01 |
| 90 to 150 Hz, steady | 0.87 to 0.98 | the same |

Six of seven generated kicks with a snare on top or up to 30 ms after are heard as before (0.99 or
more of what they were, on average); a quiet one under a loud snare falls from 0.97 to 0.93.

Not done, a body under about 160 Hz: the shares of the lows' gain in their lowest two bins (0.5 to
0.7) and of the body's to the lows' (0.3 to 0.7) are those of a kick falling from 150 Hz with a
snare on top, so no threshold on either parts them.
