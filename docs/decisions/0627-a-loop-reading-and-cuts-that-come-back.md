# 0627. A loop reading, and cuts that come back with the loop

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
onsets and for the band groups' levels, and a quarter from the pitch classes. It has 16 steps a bar
where the units have 4: at 4 a loop track's onsets read as unlike as -0.72.

`SongMapStore.analysisRevision` is 20: every map is made again once. A track with no bars has no
reading, and its camera is as it was.

**The draw**, `LoopDraw`: a bar takes the random draw of the bar it repeats, and its own as the loop
weakens (0.88 to 0.70). `wear` frees it by how often it has come.

**The cuts**, `LoopCuts` (Loop Cuts, default 1): whether a loop's cuts run, the 1, 2 or 4 bars between
them and each view are such draws, so nothing holds a set of views, an order or a count (rule 18). The
course's mark-down of views just seen becomes a pull to them by the loop's strength. A return takes back
the orbit's turn since, or each round would show the view from farther round. The stay follows the last cut. Runs
of cuts by the older patterns are drawn half as often, a fifth in a strong loop.

| Track | Strength 10%, median, 90% | Cuts at 0 | At 1, three seeds |
|---|---|---|---|
| PCB, "Delay Offset" | 0.55, 0.88, 0.94 | 0 | 13, 36, 30 |
| Josh Wink, "Higher State" | 0.50, 0.87, 0.93 | 105 | 106, 104, 107 |
| Michael Jackson, "Billie Jean" | 0.57, 0.74, 0.84 | 47 | 25, 18, 23 |
| Vladislav Delay, "Otan Osaa" | none: no bars | 0 | 0, 0, 0 |

On the loop tracks 6 in 7 of the loop's cuts come 4, 8 or 16 beats after the last cut, and half go to a
view cut to before.

## Alternatives considered

- **The units' similarity, scaled again** — rejected: what the centering took out isn't in it.
- **The loudness as part of the likeness** — rejected: a filter that opens over a loop made it none.
- **Blocks of seconds without bars** — rejected: they fall anywhere in a loop.
- **A phrase of 2 to 4 views in a fixed order** — rejected before it was built: a script (rule 18).
- **Wear low on whether the cuts run** — rejected: one unlucky draw left most of a loop without them.

## Consequences

- The first round of a loop reads weak, since nothing before it is alike. A reader that looks ahead
  sees the strength come.
- A song over a fixed drum loop reads 0.85 to 0.89 before the voice comes in, near a loop track's weaker parts.
