# 0576. The bass coming back is a drop

- **Date:** 2026-12-24
- **Status:** accepted, unseen live
- **Amends:** [0437](0437-a-bass-return.md) (the largest bass returns), [0541](0541-drops-the-map-misses.md)
  (what counts as a missed drop), [0555](0555-loud-parts-that-read-quiet.md) (tracks loud throughout)

## Context

The owner, on Ed Rush & Optical's "Chubrub" at 0:52.7: "missed this drop". On 2026-12-17, at the same
place: "didn't properly detect this first drop". The bass goes at 0:40 and comes back whole at 0:49.4
under drums that never stop. The map's intensity counts onsets, which thin out there, so it falls from
0.7 to 0.3 over the drop, and no finder that reads the intensity can see it. ADR 0437 answered it as a
bass return, a lighter moment than a drop, by its builder's choice. The part after it, the track's
loudest and deepest, read at 0.28 to 0.45, since a track that is loud throughout was lifted less.

## Decision

**A bass line gone for 6 s or more that comes back whole, with the drums on and the low bands up by
0.17, is a drop** (`FoundDrops.bassDrops`), found as the stops are: at most three a track, none within
64 beats of another drop, and none in calm music. It is built up to for two seconds at most, since a
longer build gathered Chubrub's open strands into a fogged ball (ADR 0437). The bass must have played
before, so a line that enters for the first time isn't one. Smaller returns keep ADR 0437's answer.

**On hard music, a part with its lows at their fullest is lifted whole**, however much of the track is
as loud (`FierceParts`). Chubrub's part after the drop now reads 0.71 to 0.87.

On 18 songs' maps this adds two drops: Chubrub at 0:49.2 and Stealing Fat at 0:27.2, where the low
bands rise by 0.76. Hardcore Raver's bass returning under a kick as loud, 0.13, stays a shift.

## Alternatives considered

- **Weighing the lows more in the map's intensity:** it moves every track's drops, and the maps have
  to be made again.
- **A larger bass return:** it has no burst, which is what the owner missed twice.

## Consequences

- A hard track's parts with full lows read nearer to one another, so its looks rest less in them.
