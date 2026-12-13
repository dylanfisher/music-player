# 0300. A map in the first look's ease aims it

- **Date:** 2026-12-13
- **Status:** accepted
- **Amends:** ADR 0274 (99v0b)

## Context

Phase 99, build-order item 14, 99v0b: "making sure we identify the first part of a song after
changing tracks immediately" (the owner, 2026-12-10). A track played before has its whole map
stored, and `SongMapper` hands it over a few frames after the track starts. The director picks
the track's first look at its first step, before the map comes: from the tags' prior, or with no
genre tag from the neutral guess, unmeasured, so with no hard formation. The map then leads the
character over `TrackCharacter.mappedSeconds`, but the first look stayed the guess's until the
first section changed it.

A first design (f5fcbb5d, reverted) made the first look wait up to half a second for the map.
Six tests read the first look at the first step (the look mingle's `.track` arrival, two of
`DirectorPhraseTests`, `aHardTaggedTrackMayOpenHard`, `aTrackChangeAlwaysTransitionsToANewLook`,
`FreeTimeTests`' calm drift), and a held old look for half a second is a wait the owner didn't
ask for.

## Decision

**The first look is picked at once, as before.** `Director.openTrack` keeps the director's looks
and draws as they were just before it (`Director.Opening`).

**A map that comes while that look still eases aims the same change again.** At the first step
that plans from a map, while the first look's ease runs and no other change has come,
`reaimOpening` makes the `.track` change again from the kept looks and draws, with the map's
character as the cast takes it (`TrackCharacter.withMap`, the map's three quarters beside the
tags' quarter), measured, and the cast drawn from the map. `LookDirector.reaim` then aims the
change easing now at that look: the shape eases from where it is to the new look over what is
left of the ease, or a beat if that is longer. It stays one change: its count, reason and `from`
are the same. Because it is the opening made again with the same draws, a map at 0.1 s and one at
0.25 s aim it at the same look.

**What the re-aim leaves.** The palette, still easing to the first pick's, keeps it: two
palettes are all the picture mixes. The orbs, their arrangement and the geometry keep the first
pick's, since they don't ease. The character itself goes on easing to the map's as before; only
the pick reads the map's at once.

**A map later changes nothing at once.** Once the first look has eased, or another change came,
the director's cadence takes the map up: the next section's or phrase's change.

**A map there from the first step** opens on the character so far, as before ADR 0300, and is
not aimed again: `DirectorPhraseTests` pick the free formation a map's first step gives, and
moving it would be a second pick the step after.

## Alternatives considered

- **Waiting for the map** (f5fcbb5d): broke the tests above and held the last look.
- **A second change when the map comes.** A second transition within the first look's ease is
  the reversal the plan rules out; the re-aim keeps one.
- **Re-aiming the palette too.** A third palette mid-mix would jump the colour, or wait for the
  first palette's ease and be a second change.
- **Picking a map at the first step from its character too.** Consistent with the re-aim, but
  it moves the picks `DirectorPhraseTests` rest on, which the brief keeps.

## Consequences

- `SongPlanTests`: a map at 0.1 s or 0.25 s keeps one change and moves the formation off the
  guess's on most seeds, the same look either way; a map 1.5 s in moves no directed value faster
  than the director's limit and no share of the look's shape faster than a smoothstep over a
  beat; a map 5.5 s in, after the ease, changes nothing; with no map the first looks of six seeds
  are the ones picked before.
- A track whose map is there at its first frame and one whose map comes a few frames later can
  open differently: the second on the map's character.
- No stored data changes.
