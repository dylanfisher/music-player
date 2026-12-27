# 0638. The shaken hold only to what is near

- **Date:** 2026-12-26
- **Status:** accepted, judged on strips only; builds on [ADR 0636](0636-a-predator-the-flocks-dart-from.md)

## Context

The owner wants a dart to end by "devolving into emergent fish/swimmer like structures" (plan entry 27 C). The
plan was to leave a frightened place with ADR 0433's balance for some bars: separation, no cohesion, no
alignment and a low top speed, which makes swimmers by itself.

Tried by hand on one flock off the body, that balance alone made haze. ADR 0433's flock fills the body, where the
bound holds it in; one in the open spreads until it is thin. Without it the flock tore into a few large pieces,
crisper than those.

## Decision

**A particle that took fright stays shaken** (`shakenParticles`), by how strong its fright was. While it is, it
lines up less, slows to 0.2 radii a second, and is drawn to what is dense right beside it: the slope of the
body's density grid, cells of 0.05 radii, or past that grid the flocks' own at 0.12. The flock's own pull looks 0.23
radii off. So a torn stretch gathers where it lies, into several small bodies, some with a tail behind.

- **It drains** by chance, a third at a time, in 12 s on average for all of it. Then the flock's own pull closes the
  pieces up again, and what they meet may take them on, as before. A new fright shakes them again.
- **Nothing says that they form,** how many or when. What feeds it is the fright, and so the heavy hits.
- **Two bits of the temper's mark hold it,** 30 and 31, which moves with the particle where a grid would leave it behind
  or blur it into the dark. The mark has no free bits left.
- **A pass of its own** after the turn, so `temperParticles` keeps its rounding.

The lever is Shaken Flocks, default 1. At 0 the pass isn't run and the bits stay 0. It does nothing at Shoaling 0 or
Many Flocks 0.

**What others may read:** bits 30 and 31 of the mark, 0 to 3. Like the time since the fright they stand still in one
that went back to the body.

## Alternatives considered

- **ADR 0433's balance as it is** — rejected: haze, as above.
- **The grid, beside the fright** — not tried: the flocks go some radii in 12 s, so it would have to be carried along.
- **Swimmers handed to alarmed places** — not needed, and a share handed out is what the plan wanted to avoid.
- **Part of Shoaling** — kept apart, so the dart can be seen without what it leaves.

## Consequences

- By hand there are about nine small bodies 14 s after a strike, against two without, and by 20 s most have
  joined up. On "BIOS (Fear)" from 0:36 there are more and smaller ones than at 0, with dark round them.
- Where kicks keep coming, about half of the flocks' particles or more are shaken at any time ("BIOS (Fear)"), so
  there it is a state, not an event.
- One more pass over the flocks' own list, until 36 s after the last fright. Not timed on `mbp2021`.
