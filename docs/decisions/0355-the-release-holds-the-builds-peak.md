# 0355. The release holds the build's peak

- **Date:** 2026-12-14
- **Status:** accepted

## Context

Phase 99, item 10. The build's release (ADR 0325) throws the flock out at a drop's burst with
the rise at the burst's frame. The owner read round 2's stills as the release reading on
06-caspa-louder and not on 18-goldie-inner-city-life, and the plan's Result put it down to a stop
before 18's drop zeroing the build. A stop does zero it where the build is the lead-in's: a drop
reading with a stop ends the lead-in's build at the stop's start (`DropLeadIn.target`), and the
rise lets go within a tenth of a beat, so a drop after a stop would throw nothing.

## Decision

**The release throws the build's peak, held through a stop** (`BuildRelease.hold`). Each frame
the director passes it the rise; while the rise falls from its most, the most is held for
`holdBeats` (4, about a bar), then eased down to the rise over `letGoBeats` (1). The drop's burst
throws the held peak or the rise at its frame, whichever is more, and spends it. While a throw
runs nothing is held, so the rise letting go after the drop is not thrown again by a second
burst. A stop of up to a bar before the drop throws what the build reached; a longer one, or a
build that winds down with no drop, lets it go.

The rise itself still lets go in the stop: the flock springs out of the gather during the
silence, and the throw at the hit carries it further.

## What the corpus shows today

With today's features (source hash `03d93fe5`) and the director at the tip, no corpus drop the
release reaches has a stop that zeroes its rise (director timeline at 120 frames a second):

| drop | rise at the burst | most in the 4 s before | release's peak |
|---|---|---|---|
| 06-caspa-louder 55.0 s | 0.951 | 0.951 | 0.951 |
| 06-caspa-louder 192.4 s (a stop from 189.1 s) | 0.001 | 0.098 | 0 |
| 18-goldie-inner-city-life 74.5 s | 0.963 | 0.963 | 0.963 |
| 18-goldie-inner-city-life 314.5 s | 0.741 | 0.741 | 0.741 |
| 23-edrush-mystery-machine 46.2 s | 0.924 | 0.925 | 0.924 |
| 23-edrush-mystery-machine 317.2 s (a stop from 316.9 s) | 0 | 0.093 | 0 |

18's drop reading has no stop (its level stays 0.77 to 0.94 through the last bar) and its rise
is 0.96 at the burst; round 2's 0.05 was read at 74.70 s, after the burst. Its release did
start, at 0.94. On the two drops with a stop a field holds the flock through the build and the
drop, so there is no rise to hold and the release gives way to the field (ADR 0325). The hold
is for the drops where the lead-in's build is the one that falls; on these tracks it changes
no throw.

18's half-second strip across the drop, Build Release 1 against 0, shows why it seemed not to
read: in both the gathered ball high in the frame opens to fill it within 0.4 s, since the
rise letting go and the drop's own burst (size 3.0 there) throw it out whatever the release
adds. The release's own share of that throw is small beside a burst that large.

## Consequences

- No new value: the hold's beats are constants in `BuildRelease`. Build Release still scales
  the throw.
- At Build Rise 0 the hold holds 0 and the picture is as before.
- Tests: `BuildReleaseTests` (a stop shorter than the hold keeps the peak, a longer one lets it
  go; the letting go eased and the drop spending it; the director's rise reaching the hold).
