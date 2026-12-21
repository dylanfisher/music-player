# 0489. Intense breaks answered as drops

- **Date:** 2026-12-20
- **Status:** accepted

## Context

Round 8 (plan item 99, entry 4d). At Squarepusher 2:35, a run of fast edited drum breaks, the
owner: "kind of like a drop in dubstep music, would be cool to have some of the most intense
breaks really dramatic". The snapshot read section main, intensity 0.91, a medium answer. The
part's hardness (`PartReading`, ADR 0458) follows its energy, and the camera's tier (ADR 0317)
and the edge's hold (ADR 0484) read only that, so a break with no four-on-the-floor kick and no
drop got the answers of a steady medium part however dense its drums.

## Decision

`BreakIntensity` reads the break's density live from what the drums tracker already reports
(`DrumReading`: the snare, the claps and toms of `TomClapTracker`, ADR 0475, and the kick), with
no second onset detector. Each new hit adds a weight to an average over 6 beats: a snare or a
clap 1, a tom or a snare within half a beat of the last snare or tom 1.5 (rolls and fills), a
kick 0.5, so four on the floor with a backbeat is about 1 a beat. 1 to 3 a beat reads as 0 to
1, eased up over a beat and down over a bar, so one fill lifts it for a bar and lets it down.

Each track draws a threshold from its seed, 0.6 to 0.75. The reading gives the part a hardness
of the tier's turning point (the middle of `LookDirector.hardCuts`) at the threshold, one for
one with the density past it, and the director takes the larger of it and the part's own
(`Director.partHardness`) wherever the tier or the edge's hold reads the part. So a dense break
takes the hard camera tier and a held hard edge as a drop's part does, through the tier's band
(0.05 either way), which is the density's band too. A drop's one-off events, the burst, the look
change and the hue jump, read the map and the drop, not this, and stay the drop's. Behind Break
Intensity, default 1; at 0 the hardness is 0 and the director is as before, bit for bit.

## Alternatives considered

- **Raise the part's energy instead** — rejected: the energy also sets the answers' budget
  (ADR 0482) and the part's traits; the owner asked for a drop's answers, which read hardness.
- **Count the live onsets** — rejected: the hats on sixteenths make every techno track dense;
  the drums tracker already tells the snare, toms and kick apart.
- **Fire a drop's burst at a dense break** — rejected: a camera move or a burst on a stretch of
  hits would answer single hits, and the owner asked for the manner, not an event.

## Consequences

On a track with a map the tier turns hard at once but turns softer only at a section's start
(ADR 0458), so a dense break mid-section keeps the hard camera to the section's end; the edge's
hold decays on its own bars. Entry 4's verb per drum is not wired here. Unjudged on
Squarepusher 2:35: the weights and the 1 to 3 range are guesses until the owner looks.
