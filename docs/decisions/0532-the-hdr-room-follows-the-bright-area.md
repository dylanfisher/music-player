# 0532. The HDR room follows the bright area

- **Date:** 2026-12-23
- **Status:** accepted, unproven on an HDR screen

## Context

The flock's light stops at two over the knee (`FlockRenderer.highlightRoom`) however much more the
screen can show, since a whole bright body at the screen's peak is a glowing slab. The accents
pass it, but a spark or a thin line of the flock in a dark frame stays as flat as a full one.

## Decision

**While little of the frame is bright the flock's cap rises from two to six over the knee**
(`HighlightRoom`), pixel by pixel in the last pass, by one lever, HDR Highlights, 1 by default.

- **The measure** is `WhiteCount`, which gains a count of pixels past twice SDR white, the accents'
  light in it, so the two share a budget. It counts the light as drawn with the room shut:
  otherwise opening the room would raise the count, shut it, and pump.
- **When:** past 2% of the frame bright the room shuts, in 0.15 s from twice that; under 1% it
  opens over 4 s; between, it holds. On generated music at headroom 8, hard music had 0 to 1.1%
  bright and the room open, calm music 5 to 7.5% and the room shut, today's picture.
- **The accents** keep their peak, and the flock's cap stays one under it, so a hit still stands
  out. They are never dimmed under what they were.
- **The director** gives the calmest music 0.6 of the lever's room, by the calm it shows.
- **Dense Light** keeps the usual cap, so a dense core doesn't rise with the sparks round it.
- **The screen's headroom is followed, not copied** (`HeadroomFollow`): 0.08 s down, 0.4 s up, so
  a step of the brightness or another screen doesn't jump the picture.
- **On SDR**, and with the lever at 0, every pixel is as before to the bit.

What a screen gives decides what is seen: at an XDR's 500-nit setting (headroom about 3.2) there is
nothing over the usual cap; the rise starts at about 4.1 and is whole at about 8.1.

## Alternatives considered

- **A wider room always** — rejected: calm music's wide bright areas become the slab.
- **A room by the frame's mean light** — rejected: a dim haze and a few sparks have the same mean.
- **Counting the light with the room open** — rejected: it is a loop that pumps.
- **A bloom round the highlights** — rejected: a haze; the owner wants sharp light per pixel.

## Consequences

The threshold is in share of the frame, so the same sparks open less room on a close view. The
2% and the calm share are judged on stills divided by the headroom, not on a screen that shows them.
At 2M particles and 2560x1440 on an M1 Max the frame's GPU time is what it was, 12.25 ms against
12.26 in hard music and 6.30 against 6.31 in calm; the lever at 0 or 1 costs the same.
