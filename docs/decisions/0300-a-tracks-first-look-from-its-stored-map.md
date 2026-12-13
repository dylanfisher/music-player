# 0300. A track's first look from its stored map

- **Date:** 2026-12-13
- **Status:** accepted
- **Amends:** ADR 0274 (99v0b)

## Context

Phase 99, build-order item 14, 99v0b: "making sure we identify the first part of a song after
changing tracks immediately" (the owner, 2026-12-10). A track played before has its whole map
stored, and `SongMapper` hands it over off the main thread a few frames after the track starts.
The director picked the track's first look at its first step, before the map came: from the
tags' prior, or with no genre tag from the neutral guess, unmeasured, so with no hard formation.
The map then led the character over `TrackCharacter.mappedSeconds`, 2 s, but the first look
stayed the guess's until the first section changed it. A track the director could have known
at second 0 opened with a generic warm-up.

## Decision

**The first look waits for the map, up to half a second** (`Director.openingWaitSeconds`). A
stored map comes in a few frames; one made on the spot takes seconds, and the first look doesn't
wait for it. While it waits the last track's look holds, and its change to the new one eases as
before, over two to three bars.

**A map in time is the character at once.** When the director plans from a map before the first
look, `TrackCharacter.take(mapped:)` sets the traits to what `advance` would have eased them to
(the map's three quarters beside the tags' quarter, or the map's alone), measured, and the first
look is picked from them. The traits jump there, as they already do at a track change
(`startOver`); what is drawn of them, the director's `shown` hardness and calm, still eases over
2 s, so no picture jumps.

**The beat clock** starts on the map's grid when it has begun no beat yet, and otherwise hands
over (ADR 0299): a stored map at a quarter second takes the grid at once.

Everything else of 99v0b's opening read stays as planned for slice C: the map made ahead, which
is what makes this wait pay on a track not played before, the sketch, the richer prior and a
first look committed with hysteresis.

## Alternatives considered

- **Picking at once and picking again when the map comes.** A second pick within the first
  look's ease is the reversal the plan rules out.
- **Waiting for any map, however long.** A track mapped on the spot takes 1 to 8 s, the old
  Mac tens; the live opening is better than a held old look for that long.

## Consequences

- `SongPlanTests.aStoredMapInTheFirstFramesPicksTheFirstLook`: a map handed over at 0.1 s gives
  the traits, measured, and on 10 or more of 12 seeds the first look, of a map there from the
  first frame; a track with no map picks its first look from the guess after the wait.
- Without a map the first look comes half a second later than before.
- No stored data changes.
