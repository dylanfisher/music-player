# 0577. A heavy mass that passes and draws out a tail

- **Date:** 2026-12-24
- **Status:** accepted, unseen live

## Context

The third impact of plan entry 4u: an unseen mass passes outside the body and pulls, the near side draws
out into a long tail, some of it is lost and the rest falls back. It was built once and left out (ADR
0562): the flock's bound at 1.57 radii stopped the tail, which lined up along it as a clean arc or only
bulged. The larger world (ADR 0573) now lets up to 6% of the particles live past that edge. The body may
not move as one sheet, look bent by a lens, or jerk.

## Decision

**The tail has a line of its own, and each particle a distance of its own along it** (`FlybyShaders`).
The line runs from the body toward the mass (`FlybyPath`). The further out along it, the later it follows,
so the tail bends and swings behind the mass. Particles lie across it on a few turning folds, so it frays.
How many go falls off fast with their distance from the mass, and half the near side stays, so the far side
hardly moves.

**Two kinds make it one tail.** Most stop at distances of their own up to 1.5 radii, fewer the further
out. Those the larger world may take go on to near the mass, 1.7 to 2.2 radii off at its nearest, in a
small kernel of their own over what is out there. The pull rises and falls with no jump.

**What it leaves outside is let be for a while.** Let go all at once the tail burst into a ball, since the
outer flock parts where it crowds. That parting is almost off while a mass passes and comes back over about
9 s, and for as long more of them may stay out before they turn home.

**It is one of the staged impacts** (ADR 0566), so it starts up to three bars ahead, follows the map's
position and is nearest on the beat. Its moments (`FlybyMoments`) are a part that comes in louder and isn't
a drop, a riser or a filter's sweep that leads to no drop, and the bass's pitch or a filter moving far, in a
part of intensity 0.45 or more. It waits 45 s from any other impact and 12 from a comet or a burst, keeps
20 s from a drop and 45 from the largest, and no slam, comet or snap follows for 45 to 120 s. A chance, the
track's leaning and how lately one came decide. The camera doesn't answer.

The lever is Heavy Flyby, default 1; F sends one by hand, nearest after four seconds. At 0 neither kernel
runs.

## Alternatives considered

- **A pull toward the mass, or toward spots in its wake** (the first build) — rejected: whatever is near
  goes the same way, so the near side bulges and packs against the bound.
- **More of the flock past the edge** — not needed: the 6% are lit 4.5 times as bright out there, and the
  tail reads.
- **The pull inside the larger world's own kernel** — rejected: it would change that kernel's last bits at
  lever 0.
- **Moments in calm music, very slowly** (the plan's wording) — rejected: the owner wants none on calm
  music without a big moment.

## Consequences

- With Larger World at 0 the tail ends short of the bound, a third as long.
- With no map there is none but by hand.
- It is rare: over 13 tracks, five plays each, 15 came, all on five of them.
- On a smooth ball a thin dimmer band can show where the two kinds meet.
- What stays out spreads to a faint dust over one side of the picture for ten seconds or so.
