# 0295. The analysis's known gaps: 6/8, the meter's confidence, a riff on beat 3, slow doubles

- **Date:** 2026-12-12
- **Status:** accepted

## Context

Phase 99, build-order item 17. ADR 0274 left four readings of the deep map's bars known to be
wrong: a 6/8 reads as four with a meter's confidence of 1.00, that confidence is a threshold
on power and not calibrated, a riff or chord that turns on beat 3 every bar puts the downbeat
there at 0.5, and a slow track with an open hat on every offbeat (76 to 90 BPM) reads at twice
its tempo. No corpus track is in 6/8 or has such an open hat, so each is reproduced on a
generated signal.

## Decision

### A 6/8's bars are on its 8ths

A 6/8 with its kick on 1 (and a snare on 4) gives the low band one peak a bar. The tempo search
takes the fold of the bar it likes best inside 90 to 140 BPM, which is a quarter of the bar: a
dotted 8th, at two thirds of the 8th's tempo. The bars then read four to the bar, the length
right and the beats on a grid that isn't in the music, and the meter's folds see nothing
against four. At 120, 150, 165 and 180 8ths a minute the low band read 80, 100, 110 and 120.

`BeatGrid.thirds` reads the mid and high peaks (less the kick's) over each two beats of the low
band's grid. A 6/8's 8ths fall on 0, 2/3 and 4/3 of them and nothing falls on the second beat.
Each peak is placed at the nearest third or straight 16th within 0.06 beats; the weight on 2/3
and 4/3 counts for, on any other place but the first against. Its share ramps from 0.6 to 0.9
into a confidence, and from 0.5 the tempo grid (the bars' grid, `DeepMap.Bars.grid`) is fitted
to all the peaks at two thirds of the low band's beat, from the beat of the pair that scored.
The felt grid, the map's `beats`, is unchanged, as with drum and bass's double (ADR 0274): no
timeline figure moves. The bars' fold then reads six from the kick at a sure meter, and every
consumer of the bars counts seconds from the grid and `beatsPerBar`, which `Bars` already
allows to be 6.

What it must not take: a shuffle's swung 8ths also fall on thirds, on 2/3 of every beat, but on
2/3 and 5/3 of a pair and with the second beat played, so it scores a third; triplets on every
third of every beat score two fifths. Straight 16ths and a swing of 0.7 (`twoStep`'s) fall on
straight places. The reading is over the whole grid, not in windows as the doubling is: a DJ
mix from a 6/8 into a 4/4 is not handled. An 8th over 180 BPM can't be the grid; that 6/8 keeps
the dotted 8th (below).

## Consequences

- Tests: `DeepMapTests.aSixEightHasBarsOfSixOnItsEighths` (fails with the compound branch
  taken out: bars of four at 100), `BeatGridTests.aShuffleKeepsItsBeat` (fails when 5/3 counts
  for the compound: the shuffle at 110 is regridded to 165).
- The corpus has no 6/8, so its bars should not move; the orchestrator's remap says so.
