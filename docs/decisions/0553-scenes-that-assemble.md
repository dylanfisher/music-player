# 0553. A new scene assembles, and a big shift is shown another way

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner, live, on Untitled60: "i'd much rather see the scene slowly assemble and morph shapes,
rather than spin and change into a new shape quickly", and "represent big shifts in the track in
other ways". ADR 0552 blended a burst's new look in. Strips of its changes on that track's map
showed what a mingle still lacked:

- The camera swung about 2 radians over 4 s inside both changes watched, a phrase's own rotation,
  and a drop that changed the look pulled back or plunged on the same beat.
- A section's change had no such blend on many draws: 3 to 4 s, on slow music too.
- The patches took the new look by place alone, so a thin fringe turned as early as the middle.
- A burst's mingle out of a free look past its cap ended on the beat it started, a jump to the new
  look at once: the cap was read against the look it left. That is fixed.

## Decision

**The mingle is tuned; there is no second system.** Its switch is still Long Blend, and at 0 all of
this is as before.

- A section's change and a returning section's mingle in like a burst's: 75% on a hard, fast track,
  over up to 6 bars, to 95% on a gentle one, over up to 12.
- While a new look comes in, no section or phrase starts an eased turn or a jump to a view. The beat's
  own cut sequences on hard music go on.
- A drop's camera move is up to 85% less likely on a gentle track, and 70% where the drop changes the
  look on any.
- The patches' noise is lower where the flock is crowded, so the new look gathers there first and the
  sparse places leave last. It is drawn out along the old and new looks' own lines, a sheet, a
  column, a ring, so one strand turns after another. How much of each is drawn a mingle.

**Where the music turns and the scene stays, one thing answers** (`SceneShift`): the light, the color,
the density or the depth of focus, sized by how far the map's intensity turned into the new section.
Which one is drawn by the track's leanings, never twice running, with a second under it on a large
turn. It comes in over 1.2 to 3 s and ebbs over the bars after. Turn Answer is its lever, read without
the answers' budget (ADR 0482), which left about a tenth of it on Untitled60; at 0 nothing answers.

## Alternatives considered

- **A second blend that builds the new look apart from the old** — rejected: it needs its own
  particles, and the mingle already holds both looks in one flock.
- **The free flock's changes of its share too** — rejected: which phrase makes one depends on what has
  played, so a seek would give another picture.
- **A bigger look change on a big turn** — rejected: it is what the owner asked not to have.

## Consequences

- A section's new look arrives a few bars after the section does.
- A turn that opens with a drop, or whose look changes at once, gets no answer of this kind.
- With no map there is no turn to size, so nothing answers.
