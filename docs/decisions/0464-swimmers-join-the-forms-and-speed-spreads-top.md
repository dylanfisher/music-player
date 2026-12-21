# 0464. Swimmers join the forms, and Speed Spread reaches its top

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

Phase 99, plan entry 7, round 5. The owner, Anaximander's Time Stick 0:38: "more obvious the
little swimmer cells were a part of the circular structures (they get pulled in, etc)"; in
his frame the swimmers lay over the rings and the dark centre alike. ADR 0440's swimmers feel
the body's hits and orbs and are drawn toward the bound's centre, which fills a ring's hollow.

## Decision

**Swimmers Join** (`SwimmerJoin`, the look group, 0 to 1, default 0), directed: 0.6 of the
lever on quiet music up to all of it at full drive, swaying by 0.15 either way over 53 s from
a phase drawn per track (`Swimmers.join`), marked on its row. In the swimmers' kernel, behind
`swimJoin.x > 0`, a swimmer is drawn up the density's slope at 12 times the body's top speed
a second, less as the density round it comes up to three times the body's settling density;
it gives up to 0.9 of its separation there and takes on the mean velocity round it at 3 a
second, its top raised to that speed, so a ring's own motion or the kick's pass carries it.
Where the slope is clear the pull replaces ADR 0440's pull toward the centre.

The grid can't tell the body's particles from the swimmers', and at 16,384 particles the
swimmers' cells are denser than the body (median 5.3 against 1.8), so a swimmer reading its
own cell climbs into the other swimmers. The join reads six samples a fifth of the radius
round it, past its own cell. The swimmers' own cells still pull a little: their density
rises from 3.5 to 5.4 times the body's settling density at 262,144.

**Measured** at 262,144 particles, share 0.25, 600 frames (`SwimmersJoinTests`): the body's
density at the swimmers over its own (`SwimmerPlacement.mingle`) 0.59 at 0, 0.72 at 1; the
share in its denser half 0.26 to 0.35; the swimmers' radius 0.98 to 0.87 of the body's.

**Cost:** nothing at 0 (the branch is skipped, no pass or texture is added). Above 0, six more
samples of the density grid already bound for each swimmer, in the swimmers' own kernel.

**At 0 the picture is ADR 0440's to the bit:** `SwimmersJoinHash` (opt-in) gave the same
hashes of every position and light over 600 frames, swimmers out with shoot-offs, on this
build as at the phase tip.

**Speed Spread reaches its top** (`SpreadReach`). The owner, round 5, liked Speed Spread 1.5
("some pixels barely moving, others moving very fast ... in all kinds of music"); the director
gave 0.33 to 0.77 in his frames, since it scales the orchestrator's value down to 0.65 on hard
music. Now a wander of 71 s, its phase drawn per track, takes the directed value toward 1.5
near its peak: over the top 0.3 of its swing on calm, soft music, plus 0.3 for hard music and
0.3 for a whole Slow Body share, eased in with the director at a track's start. Every music
reaches the top at the peak; hard music and a slow body stay near it longer. **This changes
the default picture.** A cells look still scales the value down after it (ADR 0275).

## Alternatives considered

- **The swimmer's own cell's density and slope**, which the step already reads — no effect at
  16k and 262k: the swimmers' cells read as the body, and the pull held them in place.
- **Widening the orchestrator's Speed Spread ranges** — the calm scaling after it still
  halved the value on hard music, the music the owner asked to push hardest.
- **A pass of its own** — not needed: the swimmers already step in a kernel of their own, and
  the hash shows the branch moves no rounding.

## Consequences

- `FlockUniforms` grows by one float4 (`swimJoin`), 157 in `theUniformsHaveNoPadding`.
- Left for the owner: the strength, judged live on a ring form (no still was rendered); the
  per-swimmer shape (length, curl, a ring of a few, a pair) is not built.
