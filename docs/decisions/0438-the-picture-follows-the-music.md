# 0438. The picture follows the music

- **Date:** 2026-12-17
- **Status:** accepted

## Context

Phase 99, item 23, part 3. The owner's snapshots of 2026-12-15 name five places where the
picture doesn't follow the music, and two of 2026-12-16 and 2026-12-17 a sixth:

| point | owner's note | moment |
|---|---|---|
| 1 | "the beat has stopped but the shape is still doing the pulsing/swelling" | Love Hurts 1:00.2 |
| 2 | the swell "slightly off tempo" | Love Hurts 0:28.8 |
| 3 | a "single heavy kick drum that should have more force" | Love Hurts 1:11.4 |
| 4 | the bass should push harder "for ~8-16 beats after" a big drop | Bushido 1:05.3 |
| 5 | a crash "misread as drop", on a track of "lulls and crashes" | Otan Osaa 0:39.9 |
| 6 | "kick drum looks a bit too soft"; beside the snare it is "hardly noticeable" | Traversable Wormhole 0:38.0 |

The last three notes of part 3 (a quiet synth swell, high synth blips, the colour before a
drop) wait on the owner and are not in this record.

Each moment was read at the phase's tip, 1319725b, with a probe that runs the director over
the corpus track frame by frame and writes its answers (`FollowsMusicMeasure`,
`VISUALIZER_FOLLOWS=<id>:<from>-<to>`), and the hits' motion with the rigidity measure
(`HitStills`, ADR 0430), whose second run now takes `VISUALIZER_CORPUS_TUNE` too.

## What held

- **1, no pulse once the beat has stopped:** holds (ADR 0412). On Love Hurts the breath's
  size is 1.00 at 51 s, 0.44 at 53, 0.06 at 55 and 0 from 58; its swell 0.0127 at 51 to 52,
  0.0002 at 56, 0 from 57. No kick and no wave from 51 to 60 s. At 60.2 s nothing pulses.
- **5, a crash on a track of lulls and crashes:** holds (ADR 0414). The log reads an arrival,
  not a burst: no drop's move, no release; the look changes for the section, where the
  snapshot's build changed it for a burst. The arrival's lead-in still gathers the flock and
  dims the light (1.22 stops) over the 7 s before the crash, as ADR 0414 means it to.

## Decision

### 2. A breath of one beat swells out on the beat

The grid is on the kick (heard kicks at 64 to 76 s land at phases 0.97 to 0.05), but a breath
of one beat rose for half the beat and fell for the other, so its top stood on the offbeat,
between kicks: off tempo. Now a breath of one beat (Pulse Period's draw of 1) rises over the
first fifth of the beat and falls over the rest, its depth cut to 0.4 so the faster rise is no
faster a move: Breath on the Beat, 0 to 1, default 1; 0 is the old breath. Longer breaths are
unchanged. With Pulse Period 0 (every look a beat) on Love Hurts 24 to 33 s, the swell's top
falls at a phase of 0.20 (0.19 to 0.27), not 0.50 (0.47 to 0.52); its most 0.042 to 0.017 of
the radius, its fastest step 0.0034 to 0.0021. The cut is in the breath's depth (w), not its
size, so the rule that the breath stands down where there is no music still reads its size.

### 3. A lone heavy kick hits harder

In Love Hurts's breakdown a kick the drums tracker hears plainly over little else got the
kick of the quiet, 0.03, and a wave of 0.03: the director's kick is the drive's, and the drive
is low. Now a heard kick sets a floor under the kick, 0.6 × Lone Kick (0 to 2, default 1; 0 is
the old) × how heavy it is (the tracker's kick strength over 0.2 to 0.5) × how little else
there is (1 less the drive over 0.15 to 0.5), falling by e over half a beat
(`LoneKick`). At 71.1 s the kick 0.032 to 0.600 and the wave 0.026 to 0.480; the breakdown's
heard kicks' waves 0.02 to 0.09 become 0.27 to 0.47. A kick on a full main part is unchanged
frame for frame; the grid's own fires, with no kick heard, are unchanged.

### 4. A drop's kick whole for 8 beats

On Bushido the drop's floor (ADR 0413) was there, but a swimmers look (ADR 0433), drawn on
the drop's own change of look, scaled the kick to its drums share, 0.51, under the floor;
and the floor fell from the drop on. Now the swimmers' scale never takes the kick under the
drop's floor, and the floor holds whole for 8 beats and falls over the next 8
(`AfterDrop.holdBeats`). The kick 56 to 60 s after the drop at 55.1 s: 0.707, 0.430, 0.264,
0.171, 0.234 to 0.840, 0.840, 0.840, 0.800, 0.515; the waves after the condense's hold, 59.0
to 60.3 s, 0.09 to 0.21 to 0.33 to 0.49, against the main part's steady 0.31. From 61 s
nothing changes. The owner's own moment, 65.3 s, is 23 beats after the drop and unchanged.

### 6. A kick throws each particle its own way

The kick's motion was the thump's, a scale of the whole body, with an affine share of 0.7 to
0.95 (ADR 0430), and small beside the snare's spray. Now with each kick's wave the particles
are thrown a short way and brought back, each in a direction of its own new to each kick and
as hard as the snare's throw would pick (most a little, a few far): out at up to 1.5 radii a
second at strength 1, three eighths of the snare's, reached in 30 ms, turned over the next
100 ms and back at up to 0.54 of that, at rest by 0.27 s, as far back as out (`KickThrow`).
It is sized by the wave and Kick Throw (0 to 2, default 1; 0 is the old kick), and gives way
by the field's share of the motion, as the breath does: a field form streams along its guide
(ADR 0276). Nothing is lit by it. One throw runs at a time. The thump and the kick's wave stay
as they were. The uniforms grow by one float4.

**Out and back, not out alone.** The first throw went out only and left the flock's forces
to take each particle back. On a kick every beat that loosened the body: in the hard techno
soak test (`hardTechnoStaysTightWithoutCollapsing`) the lattice's occupancy rose from 0.256
to 0.302 and the cells' from 0.280 to 0.306, over its bound of 0.3, and the cymatics' order
under its field form fell from 0.625 to 0.549, under its 0.6. Out and back, they are 0.265,
0.283 and 0.587; given way to the field form as well, the cymatics' 0.624, and the test passes
as it stands. Out alone, at 3 radii a second, the throw had also moved the Wormhole's body
twice as far as its snare.

The kick's rms move against the snare's, 67 ms after each, at the owner's moments and one
more (300,000 particles, the kick's run against Kick Wave, Thump and Kick Throw off; the
snare's against its levers off):

| track, kick | kick wave | kick rms before / after | snare rms | kick ÷ snare before / after |
|---|---|---|---|---|
| Higher State 34.1 s | 0.04 | 0.0039 / 0.0043 | 0.0083 | 0.47 / 0.52 |
| Bushido 70.1 s | 0.32 | 0.0006 / 0.0104 | 0.0483 | 0.01 / 0.22 |
| Wormhole 38.1 s | 0.43 | 0.0062 / 0.0148 | 0.0244 | 0.25 / 0.61 |

The throw is sized by the wave: Higher State's kick at 34.1 s is a light one, and moves
little more than before. Kick Throw 2 doubles it.

## Rigidity

The rigidity measure's rms move and affine share 67 ms after the hit, 300,000 particles,
each lever's run against the same run at its old end:

| hit | rms before / after | affine before / after |
|---|---|---|
| Higher State kick 34.1 s (Kick Throw) | 0.0039 / 0.0043 | 0.54 / 0.44 |
| Bushido kick 70.1 s (Kick Throw) | 0.0006 / 0.0104 | 0.50 / 0.01 |
| Wormhole kick 38.1 s (Kick Throw) | 0.0062 / 0.0148 | 0.89 / 0.15 |
| Love Hurts lone kick 71.1 s (Lone Kick, with the throw) | 0.0000 / 0.0256 | 0.00 / 0.01 |

At every time the measure reads, 0 to 400 ms, each kick's affine share is no higher than
before; at Wormhole it is 0.39 to 0.51 from 100 to 150 ms, once the throw has come back,
against 0.72 to 0.84. The breath's change (2) is a timing of the swell, which ADR 0357
measured as a scale of the body; its depth fell, its rigidity did not change. The drop's kick
(4) is the same kick answer held longer, its affine share the kick's.

## Evidence

One frame each, the owner's moment just after a kick (Wormhole 38.13 s, Love Hurts 71.13 s,
Bushido 59.05 s), rendered by `visualizer-corpus snapshot` with the owner's tuning, the new
levers at their defaults and at their old ends (Kick Throw, Lone Kick and Breath on the Beat
0; Bushido's change to the drop's kick has no lever and isn't in its pair). Lit edge p99 /
fog / lit share; runs of the same tree differ by 0.001 to 0.004 (ADR 0416). Blind pairs,
sides by a random draw, in `/private/tmp/claude-501/s/685908227486/scratchpad/follows/pairs/`
(`pair-N/A.png`, `B.png`, `key.txt`), and the breath's timing in `point2-breath-timing.png`
beside them, not checked in.

| moment | count | old ends | defaults |
|---|---|---|---|
| Wormhole 0:38.1 | 2M | 0.253 / 0 / 0.216 | 0.253 / 0 / 0.218 |
| Wormhole 0:38.1 | 4M | 0.276 / 0 / 0.252 | 0.271 / 0 / 0.252 |
| Love Hurts 1:11.1 | 2M | 0.239 / 0.056 / 0.271 | 0.238 / 0.060 / 0.282 |
| Bushido 0:59.1 | 2M | 0.328 / 0 / 0.238 | 0.324 / 0 / 0.240 |

Within the noise, but for the 4,000,000 Wormhole's edge, 0.005 lower, and Love Hurts's fog,
0.004 higher (the lone kick's wave), both at its edge. Each pair also has its strips
(`A-strip.png`, `B-strip.png`).

## Consequences

- Three new levers in the panel's events: Breath on the Beat, Lone Kick, Kick Throw. Each at
  0 is the old behaviour.
- A swimmers look drawn on a drop no longer softens the drop's kick for its first 16 beats.
  Whether a swimmers look should be drawn on a drop at all is the owner's.
- The breath of one beat is shallower (0.4 of its depth). The owner judges it live.
