# 0627. A loop reading, and cut phrases on it

- **Date:** 2026-12-26
- **Status:** accepted, unseen live

## Context

The owner: "the more repetitive the song, the more likely we want to do consistent on the beat cuts,
4/8/16 beats etc.", and the jump cuts sometimes feel "random or inconsistent" (plan entry 26).
Nothing said how strongly a stretch repeats: `DeepMap.surprise` is scaled by the track's own spread.

## Decision

**The reading**, `DeepMap.loops`, made by `LoopFinder`: for each bar, how alike it is to the bars 1, 2,
4 and 8 before it, 0 to 1 in a byte each. From those, on decode as when made, comes the strength, the
likeness averaged over four bars before or after, and the loop's length, the shortest lag within 0.06
of the best.

`StructureFinder`'s own similarity can't be read for it. It centers the bands on the track's mean and
divides each flux by the track's mean, so it isn't comparable between tracks, and a track that never
changes is judged by its noise. The sections and letters still read it, unchanged. The new likeness
takes each bar against its own mean alone: twice the two bars' product over their power, for the
onsets and for the band groups' levels, and a quarter from the pitch classes. A test holds one loop
to the same reading in two tracks.

It has 16 steps a bar where the units have 4. On the two loop tracks the median likeness of a bar's
onsets to the bar before was -0.72 and 0.52 at 4 steps, and 0.75 and 0.84 at 16.

It reads the bars the track has, on its one grid or on spans (ADR 0529), and there is none without.

| Track | 10% | median | 90% |
|---|---|---|---|
| PCB, "Delay Offset" | 0.55 | 0.88 | 0.94 |
| Josh Wink, "Higher State" | 0.50 | 0.87 | 0.93 |
| Michael Jackson, "Billie Jean" | 0.57 | 0.74 | 0.84 |
| Vladislav Delay, "Otan Osaa" | none: no bars | | |

On made-up blocks of 2 s the free piece's median is 0.25. `SongMapStore.analysisRevision` is 20: every
map is made again once, and one with no reading leaves the camera as it was.

## Alternatives considered

- **The units' similarity, scaled again** — rejected: what the centering took out isn't in it.
- **The loudness as part of the likeness** — rejected: a filter that opens over a loop made it none.
- **Blocks of seconds without bars** — rejected: they fall anywhere in a loop, so the reading would
  say how the blocks fell.

## Consequences

- The first round of a loop reads weak, since nothing before it is alike. A reader that looks ahead
  sees the strength come.
- A song over a fixed drum loop reads 0.85 to 0.89 before the voice comes in, near a loop track's weaker parts.
