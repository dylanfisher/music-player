# 0484. A hard edge held, then decaying

- **Date:** 2026-12-20
- **Status:** accepted

## Context

Round 8 (plan item 99, entry 4b). At Shackleton 1:12 the owner saw "a very hard edged column
view for about 6 seconds ... it should have stayed on the hard edged longer ... and ease into
the softening"; at Wormhole 5:15, "i want to see the hard edged version longer, explore it
more, and see it naturally decay over time". Both in drops of hard tracks.

What sets the bound's softness, read from the code: only the showing. Each change of look
draws a softness evenly from 0 to 1 (`FormBody.draw`), blind to the music, and both the
director and the renderer ease to it over 4 s (`FormBody.showingSeconds`). Edge Swing then
moves it by up to 0.5 either way by the director's intensity (harder in a loud stretch,
ADR 0330), and on music that isn't calm the bound takes 0.4 of it (`FormBody.softness`). The
burst never touches the bound: it starts a shock, a speed lift and light. So a hard edge in a
drop came from the previous showing's hard draw easing out over 4 s, or from Edge Swing
hardening a draw that was soft, and gave way to the new draw in seconds. Which of the two it
was at the two moments is unconfirmed: this change read neither the corpus nor the snapshots
(at Shackleton the showing's draw was 0.93).

## Decision

`EdgeHold` makes the edge's hardness a state of the part. Where the part turns hard, read as
the camera's tier reads it (`PartReading.hardness`, `CameraTier` with its hysteresis), the edge
eases to the hard wall over 2 s, holds there for a seeded 8 to 16 bars, then softens back to
the showing's draw over a seeded 16 to 32 bars along a smoothstep. While held it takes the
bound's softness toward 0, its hardness toward 1 (so the camera floor frames it as a hard
edge, eased by the renderer's 4 s), and holds back Edge Swing's softening push; the hardening
push stays. A change of look redraws the showing, never the hold. A part that stops being hard
starts the decay early; another hold waits until the music has left the hard tier. The bars
come from a stream of the track's seed. Calm and medium parts keep today's draw. Behind Edge
Hold, default 1; at 0 the director is as before, bit for bit.

## Alternatives considered

- **Draw a hard softness more often on hard music** — rejected: the draw still changes on every
  look, which is what cut the hold short; the owner asked for a state that lasts and decays.
- **Lengthen the 4 s ease on hard music** — rejected: it would slow every change of the edge,
  softening ones too, and the hard seconds would still depend on what the last showing drew.
- **Hold from the burst** — rejected: the burst doesn't set the edge, and a drop's part, not
  its first beat, is what the owner described.

## Consequences

A hard track's drops now show a hard-walled flock for about 11 to 32 s, then a slow softening
over 22 to 64 s, at 120 to 170 BPM; on loud music the bound took at most 0.4 of a draw before,
so the decay ends at that. Unjudged on the two moments: the owner's stills at the start,
mid-hold and late in the decay decide the bar counts.
