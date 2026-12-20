# 0461. The director's behaviour follows the part, not the whole track

- **Date:** 2026-12-20
- **Status:** accepted

## Context

The owner, 2026-12-19: "we need to make sure most parameters (any relevant?) are chosen based
on the timeframe of music, not the track as a whole". The director's calm, hardness and pace
were the whole track's (`TrackCharacter`; with a map, the map's), so Gravitational Arch's
197 s intro at intensity 0.04 was paced, gated and lit as a track of hardness 0.71. ADR 0458
moved only the camera's tier onto the part (`PartReading`). Plan entry 4 (item 31) splits the
rest: the track keeps its identity, the part sets the behaviour.

## Decision

- **The part's traits** (`PartTraits`): with the map, each section's traits as a shift from the
  whole track's, made once in the plan (`SongPlan.partShifts`, from
  `PartReading.shifts(in:)`): `TrackCharacter.traits(of:)` over the section's frames (onset
  rate, level, low bands, the grid's tempo) less the same over all the track's frames, silent
  frames left out. The part is the director's track traits plus that shift, held to 0...1.
  With no map, the sound's own traits (`TrackCharacter.sound`) averaged over the last 8 bars.
  The part eases to its traits over a bar, so a section's start moves it in one bar.
- **The mix**: the track's traits moved **Part share** (new lever, default 0.35) of the way to
  the part's; the drops stay the track's. The director's frame-local `traits` is the mix, so
  every reader of it follows the part: the looks' ease and pace, the calm drift, what the calm
  gates (comets, entrance and drop bursts, the bar accent, the gather); and `shown` eases
  toward it as before, so everything that reads `shown` (Slow Body, swimmers' calm and
  hardness, focal shell, pulse period, pump, calm and quiet light, build rise, bass return,
  field takeovers, evolving style, the camera's tier) follows with no change. Look Blend's calm
  and the plan's live-burst calm gate (`allowsLiveBurst`) read the mix too.
- **Kept on the track**: `TrackCast`, `TrackReading`'s kind, `LookDirector`'s formation
  weights and burst takeovers, `CameraStay` and the shape relay's formation filter,
  `SongPlan`'s event budget, the character log.
- **Default 0.35, not 0.7**: at 0.7 two `.soak` tests failed, and at 0.5 too. On calm music
  the part reads calm within 8 s while the track still reads neutral, so the calm haze's white
  and pace (`Ambience.step`'s `calm`) washed every shape out
  (`MusicLegibilityTests.eachShapeHasNoFogAndNoWhiteCore`, washed-out share 0.04 to 0.2
  against 0.0 to 0.005); and the drift's rate (`traits.pace`) put the cells' occupancy at
  0.301 over its 0.3 bound (`FlockRendererTests.hardTechnoStaysTightWithoutCollapsing`).
  Each reader put back on the track alone fixed its test, but moved the drift under
  `PianoFormWiringTests.aSwellOrAPunchMovesTheSurfaceOutAndBack`, which then failed (its late
  scatter is chaotic), so the share came down: 0.35 passes all three (cells at 0.2999).
  On the second Mac (M1) cells measured 0.3000 at 0.35, 0.3003 at 0.2, 0.2982 at 0, and 0.3001
  with Speed Spread's reach off (ADR 0464), so the reach is not the cause. The drift's rate
  (`rateTarget` in `Director.step`) reads the track's pace again, which brings cells to
  0.2985 there and keeps the other three tests passing. That reading moved the lit-share test
  (`theLitShareHoldsOnACalmSignal`) on the second Mac: held 0.9031 against even 0.8640 plus
  its 0.04 margin. So the rate's pace is the track's, blended toward the part's by the part's
  calm: calm music follows the part, and cells still pass there.
- Part share is not orchestrated (rule 7): it is how far the director's reading reaches, not a
  look; a wandering value would swing the director between two readings of one passage.

## Alternatives considered

- **Readers of `traits` move to `shown`** (the plan's wording): rejected for this pass, since
  `shown` lags the track's traits by 2 s, so the picture at Part share 0 would no longer be the
  old one (rule 2). The mix is read where `traits` was, and is the track's exactly at 0;
  `PartTraitsTests.atPartShareZeroTheDirectorIsAsBefore` pins a seeded run's output to the
  hash it had at caee89b2.
- **A section's traits measured absolutely** from its frames: rejected, as the map's onset
  rate is new onsets only, on a scale apart from the live one the track's traits came from; a
  shift is 0 for a section like the rest of the track, whatever the scale.
- **The part's drops**: rejected, drops are the track's event budget (rule 15's cast).

## Consequences

- At the default the picture changes on purpose (the generated map's figures below are at 0.7): a hard track's quiet intro reads calm
  (generated map: calm 0.72 against the track's 0.1) and a calm track's loud peak livelier.
- Left on the track's traits: `shown.pace` never moved from its neutral 0.5 (only hardness
  and calm ease), so the swimmers', tracers' and Self-held's pace read neither track nor part;
  easing it changes the picture at 0, for a later pass. Calm Slows the Motion
  (`TrackCharacter.paceScale`) still reads the track's calm. The camera's tier is decided
  again only on its own rise (ADR 0458), not when the mix crosses.
- 21 tests that pinned behaviour measured on the track's traits now run at Part share 0
  (`TuningValues.trackOnly` in ChoreographyTests, the row set to 0 elsewhere); none was
  loosened or re-pinned. Other `.soak` tests may need the same; the full gate will say.
- Unchecked on the owner's tracks: the corpus maps are not read by builders.
