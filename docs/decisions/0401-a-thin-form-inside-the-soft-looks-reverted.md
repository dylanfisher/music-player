# 0401. A thin form inside the soft looks: tried, reverted

- **Date:** 2026-12-15
- **Status:** rejected

## Context

Phase 99, item 23, part 1. The owner wants a sharp feature in every frame, the more surely the
faster the song, and a soft cloud only as a chosen moment, such as the field before a drop.
ADR 0400's measure found the cause of their soft frames: every sharp snapshot had a shape in
its look, and 6 of the 8 soft ones had none, a free look (vortex, shells, field, ribbons,
cells) or the sheets. The pace didn't differ between the two groups, and 5 of the 8 soft
frames were a look a drop's burst picked.

## What was tried

A soft look held a thin field form inside its body, as a force (`Companion`): a torus knot, a
torus or a helix, drawn each showing from a seed stream of its own, joined to the shapes the
frame draws in `ShapeDrive` beside the look's own, so the look, its pick, `FreeTime`, the
cast and the formation weights stayed the look director's. Its weight was its most times the
smoothstep of the mean of the track's pace and hardness from 0.45 (the neutral traits) to
0.7, times one less the smoothstep of the calm from 0.15 to 0.4, times one less how far a
drop's build or stop had come; its prominence fell with its weight. Under a free look the
treatment drew its values for the form from a stream of its own and left the camera to the
look. It showed only once every steer kernel a change of look could need was compiled. Two
strengths: a most weight of 0.35 at a prominence of 0.6, then 0.55 at 1.

## Why it was reverted

The stills were not better (`/private/tmp/claude-501/s/685908227486/scratchpad/snapshots-round-1/fix-sharp/`,
`before/`, `after-try1/`, `after-try2/`; the code is `companion-reverted.patch` there):

- **Where it showed, no edge.** On 06 (Caspa, 168.5 s, ribbons) the cloud gained a brighter
  diagonal band and no filament; the sharpness read 0.092 before, 0.097 and 0.095 after.
  A field form beside a free look acts by its weight in the mix: the skeleton's light gain,
  the darkening of the free flock round it and the steering its particles give up are each
  scaled by the shapes' summed weight (`shapeLook.w`), and the free look's fast, turbulent
  steering stays. At a weight that leaves the free look a free look, the skeleton is a
  brighter haze, not a line; at a weight that makes a line, the look is the shape.
- **Where the owner's soft frames were, it didn't show.** The quality round's soft moments on
  12, 21 and 24 are mid-tempo tracks whose traits read a hardness of 0.36 to 0.45 and a mean of
  pace and hardness near the neutral 0.45, under the gate, so their stills were unchanged by
  either strength (0.157, 0.130, 0.145 and 0.156 in both).
- The renders' own directors put shape looks, not free looks, at the owner's snapshot times on
  32, 33 and 34, so those moments don't test it.

## What would be needed

- A hold of the skeleton's particles that doesn't scale with the slot's weight: the companion's
  share of the particles on its line whole, its light whole, the rest of the flock left to the
  look. That is new terms in the field kernels (ADR 0363), not a value in the mix.
- A gate that reads the music's speed at the moment (the onsets, the locked tempo) as well as
  the track's traits, which put most of the corpus's pop and rock near the neutral pace.
