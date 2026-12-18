# 0451. The director reads kept looks

- **Date:** 2026-12-18
- **Status:** accepted; the band, the lift and the default are proposals, for the owner to
  overrule
- **Amends:** [0447](0447-auditioning-looks.md) (a keep is promoted to a checked-in table)

## Context

Phase 99, item 26, slice 4. The owner keeps looks in the audition "to inform agents/director
that these are particularly nice combinations". Slices 1 to 3 left the keeps in
`visualizer-keeps/`, read by nothing but the audition's recall. The plan's slice 4: a script
that lists them for agents, a table of promoted looks checked in with `Choreography`, each
with the reading it was kept on and for a middle its pair, and the director weighing its
picks by the table where the reading is near, behind a panel value at 0 that changes nothing
(rules 2 and 7). A look kept on a breakdown says nothing about a drop.

## Decision

**The table is Swift data** (`PromotedLook.table` in `PromotedLooks.swift`), as the module
has no bundled resources: each entry the keep's folder name, its track and time, its reading
(the camera's tier, the section's kind, the intensity) and every gene as the tuning text
writes it, as `keep.json` does. `VisualizerKeeps --promote <keep folder>` prints an entry, or
for a rejected keep its formation and palette for `PromotedLook.rejected`, reading the keep
only; `./scripts/visualizer-looks --promote` runs it. Seeded with the eleven keeps of
2026-12-17, all kept, none a middle.

**Near** is the same camera tier (`CameraTier`), the same section kind where the director
has a map (with none, the kind isn't compared), and an intensity within 0.25 of the kept
one. Tier and kind are what the plan names; the intensity separates a quiet intro from a full
drop in the same tier. Before the camera has a tier, nothing is near.

**The weighting.** At a change of look the director (`picker`) hands the change the near
entries and Kept Looks. A formation a near entry has weighs `1 + 4 × Kept Looks` as much;
then a palette a near entry has with the formation just picked, and a camera move a near
entry has with it, the same. So at 1 a near look's formation is five times as likely, and
its palette and camera follow it, which keeps the owner's combinations together more often
than three independent lifts would. A rejected keep's formation and palette together weigh
`1 - 0.5 × Kept Looks`. Every other weight is multiplied by exactly 1, and nothing draws
from the director's random, so at 0 the picks are the old ones, bit for bit.

**The numbers.** When a change picks a near entry's formation and palette both, its number
genes are laid over the panel's in `makeUniforms`, `Kept Looks` of the way, as the base the
director moves its values around: they ease in with the look's progress, and out with the next
change, from the share they had (`KeptMix`), so nothing jumps. Not in the audition, whose
genes win.

**Kept Looks is 0.5.** At 0.5 a near formation is three times as likely and its numbers come
half way.

## Alternatives considered

- **Picking a whole promoted look at once, by a chance per change.** It would bypass the
  checks a pick passes (the kernels compiled, never the current or last formation, the cast,
  the band of free looks) or need them repeated.
- **Near by distance over the whole reading.** The reading holds hundreds of values; the
  three the plan names are enough to tell the eleven apart, and a reader can check them.

## Tests

`KeptLooksTests`: an entry round-trips its keep's genes and reading; every table entry reads;
near is the tier, kind and band; Kept Looks 0 with the table changes to the same looks as 1
with no table, the numbers the panel's; at 1 a formation promoted near every reading comes at
more of the changes than at 0, over four seeds; the director at 1 with the table runs.
`scripts/visualizer-looks-test`: the listing and the mark on a temporary folder.

## Not done

Item 25 taking the table's looks as its homes; `PromotedLook.read` is there for it.
