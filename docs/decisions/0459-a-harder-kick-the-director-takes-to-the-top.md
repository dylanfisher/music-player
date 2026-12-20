# 0459. A harder kick that the director takes to its levers' tops

- **Date:** 2026-12-19
- **Status:** accepted; it changes the default picture on purpose (rule 2)
- **Builds on:** [0267](0267-every-value-orchestrated.md) (the orchestrator's table)

## Context

The owner's snapshot of round 6 (Wormhole 3:24) had Kick Throw 2, Lone Kick 2, Kick Hardness 4
and Kick Thump 0.3, each its range's top: "the extreme kick strength is unique and we can push
this idea". He kept the ranges: "the director should allow pushing them into those top ends if
it isnt already, and the default kick intensity is probably too low".

Before this, the director moved only the thump, by the orchestrator's factors (calm 0.5 to
1.15 of the panel's value, hard 0.82 to 1.6, a drop +0.28): at the 0.05 default it never came
near 0.3. Kick Throw, Lone Kick and Kick Hardness weren't directed at all; the hardness was
only scaled down by the intensity (`Direction.kick`), and the lone kick's floor by the drive.

## Decision

- **Defaults:** Kick Throw 1.5 (was 1) and Lone Kick 1.5 (1), halfway to their tops; Kick
  Hardness stays 1.5, and Kick Thump stays 0.05. The soak held them there: at the halfway
  hardness 2.75 the pinned tunnel and mirror kernels' lights drifted from the rebuilt one's
  (`OrganicShapeTests`, held to about 2.2); at 1.8 the sphere on paths of 7 orbs clumped for
  0.104 of a run against a bound of 0.1, and at 1.65 for 0.097 (`SphereGiveTests`), but at
  1.65 the pinned tunnel's lights differ by 3 units on the primary Mac, so the default is 1.5
  and the hardness's lift in a drop is 0.7, which keeps its reach near 3.4; at a thump
  of 0.06 it clumped for 0.112, and at 0.075 for 0.131. A thump of 0.175 broke `HitTravelTests`
  (far 0.30 against near 0.51). The ranges are unchanged.
- **The director moves all four** in the orchestrator's table, so each shows its marker through
  `Direction.value(of:)` (rule 7) and eases at the table's pace (rule 4). Hard music wanders
  0.95 to 1.5 of the panel's value (the hardness to 1.6), and a drop adds 0.5, which takes
  each to its top whatever the wander; the thump, from its lower default, wanders 1.5 to 3.5
  with a drop's 0.8, so it reaches its top in a drop's high wander, not all through it. Calm music wanders 0.55 to 0.9 (the
  thump 0.5 to 0.9), under the default (rule 6). A breakdown lowers none of the three new ones:
  a heavy kick alone there is a hard track's hardest moment.
- The renderer, the lone kick's floor and the corpus recorder read the directed values. The
  intensity still scales the hardness, as before.
- **A lever at 0 is off at once.** An orchestrated value whose panel value is 0 is 0 from the
  next frame, not eased off by the offset it had (rule 2): Kick Throw 0 throws none.

## Alternatives considered

- **Wider ranges** — rejected: the owner asked for the tops, not past them.
- **A separate "sparse kick" weight** driving the four — rejected for now: the lone kick's
  floor already answers a heavy kick over little else, and now rides the directed Lone Kick.

## Consequences

The kick's throw stays per particle (each its own way), so a hit doesn't move the flock as one
sheet (rule 17), and no camera move answers it (Beat Camera Punch stays 0). Calm tracks kick a
little lighter than the old defaults' share of the new ones. Stills on Wormhole 3:24 and a
calm track were not judged in this pass; the owner's next note sets a second pass.
