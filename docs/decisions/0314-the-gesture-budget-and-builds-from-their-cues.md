# 0314. The gesture budget, and builds prepared from their cues

- **Date:** 2026-12-13
- **Status:** accepted
- **Amends:** ADR 0249 (the song's plan), ADR 0313 (the score laid as a value)

## Context

Phase 99, build-order item 14, slice G, 99v0e. Every planned drop fired a burst of size 1 for
the map's largest by rise and 0.6 for every other, however many there were, and whatever kind
of music the track was: a rock song whose entrances the map reads as drops burst at 0.6 each.
A drop the music hides behind a rest, or turns into with a key change, surprises more than its
rise says. And every build was prepared over the same 8 beats (16 where drops lead), though the
deep map hears the riser, roll or filter sweep a build is made of, often long before.

## Decision

**The budget.** The score ranks the events by weight: the section's rise, plus 0.25 for a rest
before it (the map's rest or the deep map's stop) and 0.25 for a key or tempo change the deep
map is sure of (0.5) within 4 s of its start; a tie goes to the map's rank. The first gets the
largest gesture, size 1, and the strongest material is held for it (`topSection`). The next
get 0.6, up to 3 large gestures in a track whose kind counts drops as its events (dance,
breaks and bass) or whose reading is the general one, and 1 in any other kind, where a drop the
map finds is mostly an entrance. The rest get 0.35. Every event still fires, so rule 8's
cadence is the same; only its size is the budget's. A fake drop is no event (99v-a), so it gets
none. On a generated map with equal rises and no rests, the sizes are as before.

**Builds from their cues.** A drop's preparation starts at the earliest riser, roll or filter
sweep the deep map is sure of (0.5), after the start of the section before the drop and within
32 beats of it, where that comes before the usual lead. The preparation still rises 0 to 1
over the build, linearly, to the drop's beat, and the director's build eases to it over a beat,
so a plan made again mid-build that moves the start back moves no value faster than the
director's fastest.

## Consequences

- Drop sizes change on tagged non-dance tracks with more than one drop, and where a rest or a
  turn reorders the ranks. The weights are unmeasured: the corpus has five to seven risers in
  builds, no fake drops and few sure turns.
- The camera's score (99v2e) is to spend its large moves from the same ranking.
