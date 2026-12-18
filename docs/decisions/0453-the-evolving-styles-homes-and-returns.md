# 0453. The evolving style's homes and returns

- **Date:** 2026-12-18
- **Status:** accepted; the radius, the ramp and the weight are proposals, for the owner to
  overrule
- **Builds on:** [0452](0452-an-evolving-style-over-the-looks-numbers.md) (the genome),
  [0451](0451-the-director-reads-kept-looks.md) (the promoted looks and their nearness),
  [0249](0249-the-songs-map.md) (a section that returns)

## Context

Phase 99, item 25. ADR 0452's genome moves away from where it has lately been and nowhere in
particular, so over a long play it can drift far from any look known to read. The plan's rule
7 against mush makes the owner's kept looks its homes, and its "what the music does" asks that
a section that returns pull toward the genome it had before, so a chorus looks like itself.

## Decision

**A home** is a promoted look whose reading is near the music's now, as Kept Looks reads it
(`Director.promotedNear`, shared with `keptPull`): its numbers laid over the genome's axes.

**The pull.** On each phrase's downbeat with a home near, the style counts the phrases in a
row the genome has been further than 0.25 (`homeRadius`, in `EvolvingStyle.distance`'s units)
from every home. The pull is 1.0 (`homeWeight`, the sharpness aim's weight) times that count
over 2 (`homePhrases`), at most 1.0, and a candidate's score loses the pull times its distance
from the nearest home. Within the radius the pull is 0 and the genome wanders as before, so it
orbits a home and passes between homes without settling on one. A pulled phrase adds a fifth
candidate, the gene furthest from the nearest home stepped toward it by the phrase's step
size: four one-gene moves rarely touch the few genes that are off a home, and with the score
alone the mean distance from a home fell from 0.40 only to 0.35 or 0.37 (below). The fifth
candidate draws nothing from the random, and with no home near nothing is counted or added,
so the evolution is the first slice's exactly.

The radius was the largest that kept the two-minute bound with a margin while pulling clearly:
on three minutes of one seed with a home at the start, the mean distance from it is 0.24 with
the home and 0.40 without, and the genome is never within 0.24 of where it was two minutes
before (the bound is 0.2). A radius of 0.2 brought that to 0.204; 0.35 pulled little.

**A return.** The style keeps, for the play, the genome each section opened with, by its root
in the plan (`SongPlan.roots`, as the look's recall reads it). A section's first phrase where
its root opened on a genome eases back to that genome over the four bars a mutation eases over,
from the genome on screen, and the next phrase mutates on from there. A drop that returns
takes its return, not the drop's large mutation. The memory is cleared with a new play's seed;
without a deep map no section has a root, and nothing changes.

## Alternatives considered

- **A pull at all times.** With no free radius the genome comes to rest on a home and the
  two-minute bound fails.
- **Snapping to a home.** A home is reached a step at a time, so nothing jumps and a home is
  visited, not copied.
- **Taking the return at the look's recall** (`changeSectionLook`). The recall comes at the
  section's look time and only where the cast still holds the look; the genome changes on
  phrases, so it takes the return on the section's first phrase, and the recall stays as it
  is.

## Tests

`EvolvingStyleTests`: with one home at the start, the mean distance over three minutes is under
0.7 of the drift without, and the two-minute bound holds; a promoted look never near leaves the
evolution the one with none; a returning section is within 0.02 of its root's genome four bars
in, no gene moves 0.02 of its band in a frame, and it moves on; a smoke run with the real table
differs from one with none.

## Not done

The lead voice in the fit.
