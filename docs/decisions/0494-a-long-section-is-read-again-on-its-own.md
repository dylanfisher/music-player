# 0494. A long section is read again on its own

- **Date:** 2026-12-21
- **Status:** accepted

## Context

Round 9's notes found drops the map has no part for: Windowlicker 0:53 and 2:40, 2 Towers
0:59 and 5:32, Squarepusher "My Red Hot Car" 2:58. The stored maps held Windowlicker as one
drop section from 22 s to 362 s, 2 Towers as one main section from 52 s to 416 s, and the
Squarepusher moment inside one main section from 122 s to 252 s, so the director's plan,
which reads the map's sections (`PartReading`, `PartTraits`, the score), had nothing to
answer.

`SectionFinder` (ADR 0249) joins them three ways. Its boundaries are the band profile's
changes over half the 95th percentile of the whole track's changes, so a track with a few
large changes hides its smaller ones. It reads only the profile, not the intensity, so an
energy swell whose bands move little is no boundary. And its merge joins neighbors alike in
intensity *or* in profile: a riff change at the same level, or a break whose bands barely
move, is merged away. Each rule is right for the whole track, where an ambient texture
wanders past any threshold without a new part.

## Decision

After the whole track's merge, each section longer than 90 s is read again on its own
(`SectionFinder.split`): the intensity's changes over 6 s on each side (a break, a drop's
return) and over 16 s (a swell), each placed where the intensity first reaches the level
after it, and, for a track that can have drops, the profile's changes over 6 s, each against
half the 95th percentile of the section's own changes, and at least 0.1 of intensity or the
whole track's 0.05 of profile. The parts are merged, the most alike pair first, unless they
differ by 0.1 in intensity or by more than a return allows in the bands' shape (their
mean-centered distance, 0.032): a louder stretch of the same sound moves every band, and ten
minutes of a wandering pad stay one part (`aFlatPadWithSlowWanderIsFewSections`). No part
is shorter than four bars (16 beats, at least 6 s; 8 s with no beat; a
calm track's 25 s). The parts then take their kinds, intensities, ranks and returns as every
section does, so a break becomes a breakdown and its return a drop, and the director reads
them with no change. A calm track splits only at its swells.

The analysis revision goes to 7, so stored maps are rebuilt.

## Alternatives considered

- **Loosen the whole track's threshold or merge** — rejected: it shatters short songs and
  ambient tracks, whose parts the whole track's pass already finds.
- **A second pass over every section** — rejected: a section under 90 s is short enough that
  the whole track's pass already resolves it, and leaving them alone keeps short songs' maps
  as they were.
- **Read the drops from `DropReader`'s moments instead** — rejected: a moment has no part, so
  the plan's looks, roles and part traits would still span the whole stretch.

## Consequences

A long track gets more, shorter parts, each with its own kind and energy, which 4d's break
density and 4h's courses answer. The constants (90 s, 16 s, 0.1, four bars) are guesses from
generated curves; none of the three round 9 tracks is in the corpus, so the owner judges them
by ear.

**Amended 2026-12-23:** the changes of intensity were placed 1.4 s late; every boundary now goes
to the music's step ([ADR 0527](0527-a-section-starts-on-the-musics-step.md)).
