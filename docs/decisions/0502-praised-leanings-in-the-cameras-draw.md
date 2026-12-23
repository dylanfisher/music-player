# 0502. Praised leanings in the camera's draw

- **Date:** 2026-12-21
- **Status:** accepted

## Context

Phase 99, plan entry 4q. The owner, on round 9's praised moments: they "aren't steadfast
rules ... just emergent properties that i like". The survey of 16 praised states against 29
others found a camera that isn't the full shot in 7 of 16 against 3 of 29: 35 of the 45 states
were full, because sections before a track's peak held cuts to full alone (`CameraPlan
.heldSizes`, ADR 0343) and after it a cut drew far, full and close evenly
(`CameraShot.cutSizes`, ADR 0315). The kick read in Acid Schroeder 2:12, a close push, and not
at 1:43, a full orbit, in the same section. These change what the camera draws by default,
with no lever of their own, so the director's output at Part Share 0 and the new levers at 0
(`PartTraitsTests.atPartShareZeroTheDirectorIsAsBefore`) would move with no way back.

## Decision

**Praised Leanings**, a director toggle, default on, makes round 9's camera leanings weights
in the draw, never rules:

- Sections held back before the peak take full or close (`heldSizes = [.full, .close]`); far
  stays out of them, as a dim haze on a shape's look. A cut draws among far, full, close and
  close (`cutSizes`), so close comes twice as often as each other size.
- The look round from inside (`CameraExplore.lean`, ADR 0315's amendment) leans in on a quiet
  part of a fast track, not only a calm one: the part's energy (`PartReading`) counts as calm
  under 0.15 and not over 0.4 (`leanEnergies`). The owner saw it at Lover's Acid 5:01, track
  calm 0.09 and part 0.07, where `shown.calm`, moved a third of the way to the part's by Part
  Share, left the lean near 0. Off, the lean reads the calm alone, bit for bit.
- The nudge and flip (ADR 0466), which praised Acid Schroeder 2:03 and Lover's Acid 3:05
  ran, is in the rise's and the after's families twice (`CameraPlan.families`).

Off, the camera draws as before: `CameraShot.evenSizes` live, and with a map
`CameraPlan.evenHeldSizes` and the nudge and flip once in a family. `SongPlan` lays the camera's plan twice, with the leanings (`camera`) and without
(`evenCamera`), and the cuts read the lever's. A close shot is framed by the floor as every
shot is (`CameraFloor`), so it never puts the eye inside a fog of flock; only a move that asks
for it goes inside.

## Alternatives considered

- **One lever per leaning** — rejected: each is a small weight the owner judges by eye
  together; the toggle exists so the before-hash can still be reached.
- **A number lever scaling the weights** — rejected: a size list and a pattern family are
  drawn by index from a seeded stream, so a fraction has no clean meaning there.
- **Repinning the before-hash** — rejected: it pins the director before the new levers, and
  would lose its point.

## Consequences

- The swimmer showings' leaning (ADR 0488 amended) needs no part of this: Swimmer Showings at 0
  already shows none.
- Tests that pinned the even sizes or the held full size and whose point is that value moved
  to the new ones; tests whose point is something else hold the lever off.
- Left: unjudged by the owner; the weights are the survey's guesses.

Amended 2026-12-22 (plan entry 4q, leaning 4): on music that isn't calm, the track's and the
part's, a field takeover (ADR 0257) round a hard form (`Formation.hard`) draws 1 to 6 phrases
evenly in place of 1 to 3, and rests 1 phrase after it in place of 2. One draw serves both, so
the run's other draws stay. A form that gives way to a softer one leaves the field its usual
3. The owner, at Lover's Acid 3:05: "how much time the hard edged rods/columns/pillars have to
mingle with the rest of the flock". A long takeover also holds the section's look for as long.

Amended 2026-12-22 (plan entry 4q, leaning 6): `LookOrder` draws each change of look from a
stream of the track's seed; at 0.15, a hard form in music that isn't calm holds the build mood's
noise (0.15), alignment (6), dense cells (0) and Local Order for the look, in a main part or a
drop. It eases over 2 bars; the build's slime, waves and gravity stay out. All guesses.

Amended 2026-12-22 (plan entry 4q, leaning 7): with no map, hard music's phrase cuts bring a new
formation every third phrase in place of every other, and a cut's one axis is the palette or the
camera three times in four in place of two (`LookDirector.cutAxis`), as the praised cuts changed
one thing round a form that stayed. A map's sections already hold theirs. Guesses.
