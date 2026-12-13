# 0296. The snare as a twist, and a snare that is no kick

- **Date:** 2026-12-12
- **Status:** accepted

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
Each turns the other way from the last, so a backbeat twists the flock and untwists it. Its size
is Snare Twist times the director's kick (`KickWave.size`), so it is large on hard music and
near nothing on calm, given way to a takeover, a macro-event, a field or a drop's move, and none
within `CameraCuts.afterBurstBeats` of a burst or comet (rule 8), as the kick's wave is. The
director puts it, signed, in `Direction.snareTwist`.

**The twist is a force** (`SnareTwist`, `snareTwist` in the steer pass; rule 17). Two thin
fronts leave the plane through the center, one each way along the formations' axis (`u.axis`),
and turn what they pass about the axis at an angular speed `K · exp(-x²)`, x a particle's
distance from the nearer front in widths and `K = angle · pace / √π`, so a free particle turns by
`angle` in all and ends at the speed it had. The acceleration is the exact change of that speed,
the fronts' passing and their rise from 0 at the center together, so nothing jumps at the snare
and a particle at the center, which only the rise passes, keeps no spin. Its band lights with a
glow it keeps no hit of, by how far it is from the axis, so what the twist moves lights. Like the
kick's pushes it raises a particle's top speed by the speed it adds, times Snare Speed Allowance,
only while it acts.

Against the kick's wave, so the two read apart at a glance: a turn about an axis where the kick
is a push out from a point; planar fronts that sweep along the form where the kick's is a
spherical shell; 6 radii a second where the kick's wave is 2, 0.3 radii wide where it is 0.4;
0.15 radians at size 1, 0.15 radii at the flock's edge, where the kick carries 0.2 radii; and a
glow of 0.8 where the kick's is 1.2. One twist runs at a time and a snare during one starts
none, since replacing it would end its force in a frame (rule 4); a twist is over in 0.27 s, so
a backbeat's snares, two beats apart, always start theirs, and only a roll's are skipped.

**One uniform lane**, at the end of `FlockUniforms` (`snare`): the angle, signed and times Snare
Twist Push, the fronts' distance from the center, the glow, and the allowance. The fronts' speed
and width are constants in the shader's source. `theUniformsHaveNoPadding` grows by 16 bytes.

**Values** (rule 7), each with its panel row, help, marker and ADR 0267 row:

| value | range | default | driven by |
|---|---|---|---|
| Snare Twist | 0–1 | 0.8 | the heard snare, times the director's kick, as Kick Wave |
| Snare Twist Push | 0–4× | 1 | `ParameterOrchestrator`: calm 0.55–1.05×, hard 0.8–1.45×, build +0.12, drop +0.25, break −0.2, 104 s wander |
| Snare Speed Allowance | 0–1 | 1 | `ParameterOrchestrator`: calm 0.6–1×, hard 0.85–1×, break −0.2, 126 s wander |

The specs are appended last, so every older value keeps its seeded phase. **The fronts' speed and
width stay fixed**, as the kick's do (ADR 0292): the turn's speed grows with their ratio, so
directing either would move how hard the twist turns as well as its shape.

**The measure** (`HitStills`) gains the snare: twists counted where they land, a lever of its
own, strips around a snare (`VISUALIZER_HIT_KIND`), a table of a corpus track's first seconds
from the trackers' hits (`VISUALIZER_HIT_SECONDS`), and each table read in a wider window,
−30 to +250 ms, beside the measure's −30 to +100 ms: a force builds over frames, and the fronts
of both drums take 150 to 250 ms to cross the flock's bulk. The measure's own window and the
corpus run's figures are unchanged. The generated bar moves into `Fixtures` (`HitBar`), which
`HitStills` and the tracker's test both read.

## Consequences

- At Snare Twist 0 no twist starts, the lane is 0, and the steer pass adds exactly 0: the flock
  moves bit for bit as with no snare heard (`FlockEventsTests`). On the generated bar the row
  with Snare Twist 0 reads the tip's figures exactly (kick 0.45, off-beat kick 0.00, snare 0.78,
  null 0.29).
- The tracker's fix changes which kicks the director hears on any music with a snare, so the
  kick's wave and low pulse no longer fire on a lone snare; a seed-pinned test that reads them
  may move.
- The steer kernel changed: the soak runs on `mbp2021` before landing.
- Measured figures are in plan item 10's Result for slice 2.
