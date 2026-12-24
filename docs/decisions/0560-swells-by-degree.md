# 0560. Swells by degree, on any track

- **Date:** 2026-12-24
- **Status:** accepted, unseen live

## Context

ADR 0541 made each swell a drop only on a track made of them, by one cutoff for the whole track, so
a track with a few big swells between ordinary parts got nothing. The owner wants that reach on
other tracks, by degree. Against it: "a small shift is no drop" (round 17), so a false drop is worse
than a missed swell, and a track that rises all the time must not get busy.

## Decision

**How much the music round a moment swells**, 0 to 1, stands where the cutoff stood
(`FoundDrops.swelling`). It reads the minute either side, fading out: how much of it is low, how often
it rises, and how far the level and the low bands rise with it. The first two count half for the
whole track. Untitled59 reads 1 throughout and plays the same 61 swells; Spectrums, which rises
four times a minute at one level, reads 0.

**Where it is near 0 a swell may still act** (`Swells`), by a draw from the track's seed. It is found
in the level and the low bands, not the intensity, whose onsets come and go while the music stays
as loud. Its chance is a product: how far it rises on the track's range and as heard, how long it
builds (none under 1.5 s, whole from 5), how far it ends over the last 30 s, its distance from the
other events (none within 6 s) and from the end, less the more often the track rises. Where music
swells in part, both count.

A lone swell is 0.35 to 0.7 of a drop, less where the track has drops, and leaves the frame alone
unless it was all but sure. In a calm part, or one still quiet at its height, it swells the field
with no burst.

**A look's life through swells** follows the same number: where the music swells less, each uses up
more of the life drawn, and holds the look for 24 beats rather than 96.

**On a gentle track most swells are the field's alone** (added 2026-12-24). The owner, live, on
Untitled60: "this big pull apart type of effect is happening too often now, and on a slower track like
this one the pull apart should be slower". It had 24 bursts in nine minutes. `SlowChange.gentle` reads
0.91 there and 0.05 on Untitled59, which keeps its 61. Now three or four of the larger burst in a play,
75 s apart or more, and the rest widen and brighten the field. A drop's act comes in over about 1.7 s
there, not 0.06, holds and goes 2.4 times as long at half the force, and no burst's shock starts.

The switch stays Missed Drops: off, only the map's own drops, as before.

## Alternatives considered

- **The intensity alone** — rejected: 40 rises on Spectrums, none of them heard as louder.
- **Quick returns as well** — rejected: Voodoo Curse's bass comes back within a second 28 times. A
  return is an entrance's or a stop's to answer.
- **The sum of what is asked, not the product** — rejected: a long, small shift would pass.
- **A lever of its own** — rejected: it finds drops the map doesn't name, which Missed Drops says.

## Consequences

- It is strict. On 13 maps with ordinary parts two swells gain a chance: Can't Buy Love 0:47, about
  half the time, and Love Alive 0:19, about a third, as a swell of the field.
- Two plays with different seeds may answer different swells.
- On a track mostly of swells the map's own drops now stay, where it has a beat or its genre is led
  by them. No map at hand has both.
