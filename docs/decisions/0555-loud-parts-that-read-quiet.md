# 0555. Loud parts that read quiet

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner's round 16: Perc's "Tension" has "a loud drum fill and drum solo right before a drop", and
Roger Fisher's "Can't Buy Love" a "super aggressive build ... a guitar being played so quickly with a
really dark sound", and both were played as quiet parts. The intensity mixes the level, the low bands
and the onsets (ADR 0247). The solo loses its bass (0.36 of 0.89) and reads 0.28; the guitar's
strokes are few of the onsets the count hears (0.2 of 0.38) and it reads 0.14 to 0.57. Both are nearly
as loud as the drop.

## Decision

**The map's level says so, by degree** (`FierceParts`). A moment within 0.05 of the track's loudest on
the level's scale has its intensity lifted by 0.6 of what it lacks, falling to nothing at 0.2 under it, or 0.32 where
the onsets are as thick as the track's thickest. It is less on a track whose calm is over 0.2 and none
over 0.5: Untitled60 is as loud throughout and calm, which is why ADR 0248 weighs the onsets.

**On a track loud all the time the level says little.** Where over a fifth of a track would be lifted,
it counts for as much less. Without this, a tenth of 100 stored maps were lifted over more than half
their length.

**It enters in one place**, the intensity, eased over 0.4 s, and the part's energy (`PartReading`), so
light, drums, looks and budgets follow with no rule of their own. Lever Fierce Parts, default 1.

## Alternatives considered

- **A least intensity** — rejected: the levers that follow it stood still in a loud part.
- **The distortion's course** (ADR 0512) — rejected: it is lowest in both passages.
- **Changing `IntensityMix`** — rejected: it would move every section and look on every track.

## Consequences

- With no map nothing is lifted.
- The sections' own kinds stay: "Tension"'s solo is still a breakdown to the plan, whose light and
  look are its section's.
