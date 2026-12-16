# 0414. A crash on a track with no beat is no drop

- **Date:** 2026-12-16
- **Status:** accepted

## Context

Phase 99, item 23, part 3. The owner's snapshot on "Otan Osaa" (38) at 39.9 s: "misread as drop.
instead, this song has lots of lulls and crashes". `SectionFinder` names a section a drop on
loudness alone (its rise, intensity, jump and hits). 38's map has no steady beat, so
`DropReader` reads no drop there and nothing marks it fake, and `Score.events(of:)` made every
ranked drop a drop event: the director announced "drop #1 in 8 s" at 26.5 s and burst at
34.5 s.

## Decision

In `Score.events(of:dropLed:)` a section the map ranks as a drop counts as one only where the
map has a beat grid (its `beats`, or Music Understanding's `beatSpans`, which the director also
follows) or the track's drops lead (`SongPlan.leadsWithDrops`: the tags name a genre known for
its drops, or the reading is mostly of drop-led kinds; `SongPlan.dropLed` reads it). Otherwise
it is an arrival, the path a track whose drops are all fakes takes: its loud parts swell and
don't burst. The demoted drops are ranked with the map's own arrivals by their rise, and as
before the two largest swell (`SongPlan.swellRanks`). As before, an arrival is prepared for
over the plan's lead, so the flock still gathers toward it; the drop's burst, its move and its
kick are gone.

`Score.lay` takes `dropLed`, which `SongPlan.init` now works out before it lays the score.

## Measured

The corpus tracks whose maps rank drops and have no beat grid, the director's log before and
after:

| track | drop-led | before | after |
|---|---|---|---|
| 06-caspa-louder | yes (dubstep) | drops at 55.0, 192.4 s | the same |
| 11-led-zeppelin-black-dog | no | drops at 98.0, 153.2 s | swells at 98.0, 153.2 s |
| 13-atcq-award-tour | no | drop at 8.2 s | swell at 8.2 s |
| 15-miles-so-what | no | drop at 416.6 s | swells at 416.6, 468.3 s |
| 18-goldie-inner-city-life | yes (drum and bass) | drops at 74.5, 314.4 s | the same |
| 22-burial-archangel | yes (dubstep tag) | drop at 112.0 s | the same |
| 30-edrush-wormhole | yes (drum and bass) | drops at 21.2, 90.5, 246.2 s | the same |
| 37-vapourspace-worm | no | drops at 33.2, 216.1 s | swells at 33.2, 216.1 s |
| 38-vladislav-delay-otan-osaa | no | drops at 34.5, 165.9 s | swells at 34.5, 165.9 s |

06 and 18 keep their drops, as do the other drop-led tracks. Of the five that lose them, none
plainly has a drop: a rock song, a hip-hop track, a jazz tune, an ambient techno piece and 38.
On 15 the demoted drop and the map's arrival at 468.3 s both swell, the map's other arrival at
246.3 s rising less than either. On 38 the log reads "arrival #1 in 8 s" at 26.5 s and "swell:
arrival #1" at 34.5 s.

## Consequences

- `SongPlanTests.aLoudPartWithNoBeatIsAnArrivalUnlessDropsLead` holds it: on a beatless map the
  loud part after a lull is the first of two arrivals, and plays as a swell with no burst; with
  drops that lead, or with a grid, it is a drop. Fails if every ranked section is a drop.
- No director test moved: `ChoreographyTests`' 732 tests pass. Their maps with drops have grids.
- A drop-led track with no grid keeps every loud part as a drop, crash or not.
