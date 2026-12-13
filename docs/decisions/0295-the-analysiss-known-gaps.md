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

### A meter on beats that aren't in the music is unsure

The meter's confidence (ADR 0274) is how far the chosen fold's own spread stands over each other
meter's, ramped to 1 by 0.05: it says whether the accents repeat at the bar's length, and
nothing of whether the grid's beats are the music's. A 6/8 at 200 8ths a minute has its 8th
past the fastest beat (180), so `thirds` reads it (1.00) and the 8th grid isn't fitted: the
bars stay on the low band's dotted 8th at 133, four to the bar, and read a meter of 1.00.

`BeatGrid.Found.offGrid` carries the compound evidence that the grid didn't take, and
`BarFinder.bars` multiplies the meter's confidence by one less it. The bars' length is still
right, so they are kept, but the meter falls under the 0.5 that places sections from what
repeats (`DeepMapBuilder.meterForStructure`) and that the director's phrases need
(`Phrases.leastMeter`). The stored map keeps its shape; only the value changes. The dotted
quarter, a third of the 8th's tempo, would be a beat in the music, but its bar of two isn't a
meter `Bars` holds (3, 4 or 6), so it isn't tried.

The confidence stays a threshold on power, not a probability: no corpus track is in another
meter than four, so there is nothing to calibrate it against.

### A loop's turn every bar doesn't decide the downbeat alone

ADR 0274's downbeat counts where the bar's content turns, read over one bar on each side. A
loop of chords each held a bar from beat 3, over a kick alike on every beat and a snare on 2
and 4, puts a turn on beat 3 of every bar, and the downbeat read beat 3, sure (0.5, the
beats' half of the agreement being their default where they set no place apart). A turn every
bar says where the loop starts, which is the bar's start only most of the time. ADR 0274 tried
reading the change over four bars on each side instead, which holds a whole loop of one, two or
four bars and turns only where a part enters or leaves: it read the riff right, and over the
corpus it left fewer downbeats sure.

So the four-bar reading is added, not swapped in, and only for a loop: where at least 3 bars
of 4 have the one-bar change's turn at one place (`BarFinder.isLoop`), the change over
`loopBars` (4) on each side is a third vote beside the beats' accents and the one-bar change,
with the same rule (a window votes with 2 turns or more, and the agreement is the least of the
votes). Where a part enters on beat 1 every 8 bars under the loop on beat 3, the two changes
disagree and the downbeat is unsure (0.00). Where the part enters on the loop's own turn, or
nothing enters, the loop's reading stands. The vote doesn't move the downbeat to beat 1: one
turn every 8 bars against one every bar is no evidence for a place, only against the loop's.
A loop with nothing entering stays as sure and as wrong as before: nothing in the content tells
a loop on 3 from chords on 1.

### Slow tracks doubled: not fixed, and what it needs

Hip-hop at 78, a kick on 1 and 3, a snare on 2 and 4, a closed hat on each beat and an open
hat twice as loud ringing 120 ms on each offbeat, reads at 156 (`doubledByMids` 0.74, from the
highs: the open hats cover 0.95 of the beats and outweigh the on-beat highs 1.73 times); at 85
it reads 0.32 and keeps its tempo. Tried here: a reading of the highs needing the kick on every
beat of the low band's grid, as under Full Force (28), where the kick plays 1 and 3 of the
doubled bar, against hip-hop's kick on every other beat. It doesn't tell them: the snare's
body reaches the low band, and its peaks there are not 1.5 times under the mid peak, so they
stay among the kicks (`own(low, against: mid)`), and the two beats of a pair hold 25.6 and
18.1 of kick weight. Reverted. With ADR 0274's four tries (the highs' fall after the peak,
the rise left, the mids on and off the beats, the mids on every other beat) none of the timing
and level readings of the three flux groups separates an open hat from a snare's crack.

What it needs: a reading of the halfway peak's sound rather than its timing, which the three
flux groups can't give. Either the highs split at about 5 kHz (an open hat is mostly above,
a crack spreads down to 1 kHz) or the low band split under about 100 Hz so a snare's body
isn't a kick, each a new flux group in the builder's per-hop loop and so a new feature cache.
Two things stand in the way and need deciding first: `BeatGridTests.drumAndBassIsFeltAtHalfItsTempo(crackOnly: true)`
makes its crack of differenced white noise, the same sound as `SongAudio.hat`, so any reading
of the sound fails it or passes the open hat; and the only corpus track that doubles from the
highs is 28, so a change is judged on one real track. No corpus track has such an open hat.

## Consequences

- Tests: `DeepMapTests.aSixEightHasBarsOfSixOnItsEighths` (fails with the compound branch
  taken out: bars of four at 100), `BeatGridTests.aShuffleKeepsItsBeat` (fails when 5/3 counts
  for the compound: the shuffle at 110 is regridded off its beat).
- `DeepMapTests.aSixEightTooFastForItsEighthsHasAnUnsureMeter` fails without the factor
  (meter 1.00 at 133 BPM, four to the bar).
- `DeepMapTests.aLoopTurningOnBeatThreeIsNoSureDownbeat` fails without the loop's four-bar
  vote (beat 3 at 0.50); `aLoopTurningOnTheOneIsASureDownbeat` fails with the four-bar
  reading as the only change, ADR 0274's tried version (nothing entering: 0.00).
- The corpus has no 6/8, so its bars should not move by the first two parts. The loop's vote
  can lower a corpus downbeat where chords turn on one place every bar and a part enters on
  another; the orchestrator's remap of the corpus says which.
