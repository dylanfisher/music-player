# 0364. A backbeat on the felt grid keeps its tempo

- **Date:** 2026-12-14
- **Status:** accepted

## Context

Phase 99, build-order item 17, the gap ADR 0295 left open: a slow track with an open hat on
every offbeat reads at twice its tempo. Hip-hop at 78, a kick on 1 and 3, a snare on 2 and 4, a
closed hat on each beat and an open hat twice as loud ringing 120 ms on each offbeat, has a
felt grid at 78 and a tempo of 156 (`doubledByMids` 0.70, from the highs). At 85 it keeps 85
(0.27).

ADR 0295 put it down to the sound: nothing in the three flux groups' timing or level told an
open hat from a drum and bass crack, so a fix needed a new flux group. Reading the peaks the
doubling's highs reading counts (`BeatGrid.midsDouble`) showed the cause is in the timing after
all. The high peaks on the felt beats are 1.0 to 1.1 on the kick's beats and 1.6 to 1.9 on the
snare's. `own(high, against: low)` takes the first out, the kick's low peak (2.9) standing 1.5
times over them, and keeps the snare's, whose body in the low band (1.7 to 2.1) doesn't. So the
summed weight on the beats is the snare's alone, on half the beats, while the open hats, 1.2
to 1.8, fill every place halfway: 28.1 against 16.5, 1.71 times, where the reading takes 1.2 to
2. Per beat the open hats are weaker than the snare (0.85 of it); the sum hides that the
on-beat weight is a backbeat of the felt grid.

## Decision

The highs and mids reading splits the weight on the beats by each other beat from the place
tried as the double's start. Where the louder of the two holds less kick (`own(low, against:
mid)`, the peaks the reading already calls kicks) than the other, by a share that ramps from
0.05 to 0.15 (`kickGap`), the beats alternate kick and snare, a backbeat of the felt grid. Then
the weight halfway must also stand over twice the louder beats', ramped from 1 to 1.3
(`halfwayOverBackbeat`), and the band's confidence is multiplied by it, blended by the gap's
evidence: `1 - backbeat * (1 - over)`. The summed reading (`halfwayStrength`, 1.2 to 2) is
unchanged and still applies.

Why the kick's alternation, and not the high weight's alone: Full Force (corpus track 28), drum
and bass that must stay doubled, has its on-beat highs on every other felt beat too (in its
windows from 0:55 on, 9.1 against 0.0, 10.9 against 1.3), as strong per beat as its cracks
halfway (twice the louder beats against the halfway weight 1.00 to 1.46). Comparing the
halfway weight with twice the louder beats alone, as first tried, took its `doubledByMids`
from 0.82 to 0.56 and its bars from 175 to 87.5. But its kick, on 1 and 3 of the doubled bar,
falls on every felt beat alike (5.02 against 5.02, 7.23 against 7.60), and its louder high beats
hold as much kick as the others or more: the gap is at most 0.05. The hip-hop fixture's louder
high beats, the snare's, hold 0.19 to 0.29 less kick than the kick's beats, the snare's body
being in the low band.

A drum and bass beat whose felt grid sits on its kick every other beat, a kick on 1 and the
"and" of 3 with a closed hat on every 8th, does alternate (gap 1.00): its hats on the beats the
kick leaves are soft, so the halfway snare stands 1.64 times over twice them and keeps the
double.

## Consequences

- `BeatGridTests.hipHopUnderAnOpenHatOnEveryOffbeatIsNotDoubled` at 78 and 85: 78 now reads 78
  (`doubledByMids` 0.00), 85 reads 85 (0.00). With the factor taken out (`0 * backbeat`), 78
  reads 156.01 (0.70) and 85 fails its `doubledByMids` under 0.25 (0.27).
- `BeatGridTests.drumAndBassWithHatsOnTheFeltBeatsIsDoubled`, a guard: 174 with
  `doubledByMids` 1.00, as before the change. Comparing with twice the louder beats without
  the kick's gap took it to 0.58.
- The existing tempo tests are unchanged and pass: drum and bass (both), after a mix, 2-step,
  four on the floor, the one drop, the offbeat stab, hip-hop under keys and from its offbeat
  kicks, the shuffle, 6/8.
- Over the corpus (`VISUALIZER_CORPUS_MAP`, mapped from the files, every track), the deep map's
  report is the same as before on all 31 tracks but the timings: 27 and 28 at 175.0
  (`doubledByMids` 0.88 and 0.82), 09 at 80.0, 23 and 30 at 170, the rest unchanged.
- The margins are narrow and set on one fixture and one track: Full Force's largest gap is
  0.05, where the ramp starts, and the fixture's open hats sit at 0.85 of the snare's beats,
  under the 1 where `halfwayOverBackbeat` starts. An open hat over 1.3 times the snare per beat
  still doubles. A hip-hop snare with no body in the low band leaves no kick gap, and doubles
  as before. No corpus track has such an open hat.
- `drumAndBassIsFeltAtHalfItsTempo(crackOnly: true)` stands as it was: this needed no reading
  of the sound, so ADR 0295's question over its crack, made of the same noise as the hat, is
  left.
