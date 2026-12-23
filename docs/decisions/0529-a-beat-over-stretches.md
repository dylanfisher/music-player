# 0529. A beat over stretches where no one grid fits

- **Date:** 2026-12-23
- **Status:** accepted; checked on five real tracks, not listened to
- **Amends:** [0301](0301-music-understandings-beats-stored-on-the-beat.md) (spans came from Music
  Understanding alone, and events snapped to the map's grid alone),
  [0414](0414-a-crash-with-no-beat-is-no-drop.md) (what counts as a beat),
  [0427](0427-a-map-of-the-part-fetched-so-far.md) (when a partial map comes, and past its cover)

## Context

254 of the 492 stored maps had no `beats`, 207 of them no spans either, and 143 of those are loud.
`BeatGrid.find` asks for one tempo over the whole track. Without it there are no bars, no phrases
and mostly no drops.

## Decision

**`BeatTracker` finds the beat a stretch at a time**, where a map has no felt grid and its calm is
under `BeatSpans.mostCalm`. A tempogram and the path through it (windowed autocorrelation, as
Grosche and Müller, IEEE TASLP 19(6), 2011), then beats by dynamic programming (Ellis, JNMR 36(1),
2007). Those always give beats, in noise too, so every 16 must lie on a line that onsets fill,
within 30 ms, better than chance would, over at least 32 beats, or they are dropped. What stays is
cut at a stop or a step of tempo and stored as `BeatSpans`: one line where it fits the whole
stretch about as well, else pieces within 12 ms of a drift.

**A felt grid still goes first**, value for value (`SteadyMapTests`, `SteadyPlanTests`). Next Music
Understanding's spans, which take our bars where they keep our beat, and ours fill the rest.

**Bars and phrases** are on the beats kept. Where there is no felt grid, the low and mid bands'
tempo grid gives both only where the onsets bear it out over as much of the track as the free
beats, on its own beats. Else `BarFinder` reads them over each stretch's beats and each span keeps
them. The director uses them at the confidence a grid's need, else counts its own.

**Readers ask `SongMap.beat`** (`TrackBeat`), which hides whether the track has a grid or spans. So
drops, snapping, bars and cuts follow the rules of a track with a grid. A span after a gap starts
its count so that the top event, else its own phrase or bar, starts a phrase.

**An early sketch.** The first partial map comes at 16 s of audio, not 30, and for 30 s past its
cover the music's character and the range of its intensity stay the map's, where the live measure
started over. No section is guessed past what was decoded.

## Alternatives considered

- **A looser `BeatGrid.find`.** It would move grids that are right today.
- **A learned beat tracker.** A dependency, and a model to run on a 2015 Mac.
- **The spans in place of a poor grid.** On a drummer drifting 3% a minute `BeatGrid.find` can keep
  one grid at a confidence of 0.48, with beats up to half a beat off, where the tracker's are within
  14 ms. That changes maps that have a grid, so it is left to the owner.

## Consequences

- Revision 14 to 16: maps are made again. Choosing the grid or the free beats adds under 1% to
  the time to map on mbp2021 (Billie Jean, 1.860 to 1.875 s).
- Real tracks: Billie Jean's grid was up to 80 ms out, now free beats and their bars cover 100%.
  Another Brick 96%; One More Time keeps its grid; Emahoy's rubato piano has none. Black Dog has
  its 8ths, at 164 BPM, over 18%: 70% have an onset of the high band, which isn't read for them,
  within 45 ms, and 16% half a beat off. At the 45 ms first tried it had none. At 30 ms 3 of
  6,800 lists of random, free or rubato onsets keep a stretch.
- A tempo that changes can leave one beat at the change up to a sixth of a second off.
- `BeatTrackerTests` holds the errors and the silence on rubato, a drone, noise and free drums.
