# 0563. Picking among the impacts, and runs of them

- **Date:** 2026-12-24
- **Status:** accepted, unseen live

## Context

An intense phrase's downbeat and a surge always threw a comet, a stop or a hardest hit always a slam
(ADR 0562), and between them an intense part of minutes could go with nothing: "Tension" had none
from 0:37 to 3:15. The owner wants the big impacts used "in more ways", and runs of them "to break up
the particle mass, change scenes, push small masses on the sides". Also: "never hard rules", and a
chain whose pattern is always the same is wrong.

## Decision

**A pick by weight** (`ImpactPicks`). Each impact's weight comes from the music (one hard hit leans to
the slam, thick drums to the chain, drive to the comet), how much of the look is one body, a leaning
the track draws, and how lately it was used, which wears off over about a minute. Nothing forbids the
same one twice.

**Small first, large at the peak.** Size follows how near the part is to the track's most intense, less
while more is still to come, and each impact leaves the next larger, forgotten over minutes. The
smaller one is, the likelier it takes a part of the body at one side: a comet passes beside the
middle on a narrower way, a slam is the same one scaled about its place.

**Runs come of themselves.** An intense part charges the flock over 40 to 130 s, drawn. Any strong
beat may let some go, seldom. Each impact, whatever set it off, spends charge and loosens the
flock for a few bars, in which another is far likelier. So a run dies away when the charge does; its
length, gaps and kinds are nowhere set. A barrage of snares or a burst uses the charge up too. A
large one late in a run, but a comet, may break the body up into the next look, mingled in over bars.

**What holds as before.** None starts over another, a burst, a takeover or a drop's act, in a build or
in calm music. The snare's barrage keeps its comets and an unclump its own. With the Slam and Chain
Detonation levers at 0 a comet is what it was, to the bit.

## Alternatives considered

- **A table of runs, or a length drawn for each** — rejected: it is the pattern the owner turned down.
- **Never the same one twice** (the plan's wording) — rejected for a weight, a rule being what it isn't.
- **A lever of its own** — rejected: each impact has one, which is its weight here.
- **Chance alone, with no charge** — rejected: impacts came evenly spread, never as a run.

## Consequences

- Over five tracks, three plays each, an intense track gets 8 to 14 in a play, up to four close
  together, and a calm one none. No two plays match.
- The replays have written drums and a flat level, so live music may charge the flock faster.
- With no map, size follows the drive alone and never quite reaches the largest.
