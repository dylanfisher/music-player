# 0500. Tracers as the look

- **Date:** 2026-12-21
- **Status:** accepted

## Context

Phase 99, plan entry 4o. The owner, round 9, at Acid Schroeder 0:57: "encourage this more for
faster and medium songs, too. there's a lot of room to explore what can be done with tracers
(how many, what color, how long, etc)"; at 1:08 and 1:16 he liked the strobe and the tracers
"in monochrome". Six days earlier (ADR 0434) he had asked for the opposite on fast music: "on
a fast song they immediately blur the image. only a small amount of particles, tracers, etc.
should be trailed so they get maximum effect". What he liked at Acid Schroeder was the tracer
palette as a look: a few long lines over a dark body, not more streaks.

## Decision

**Tracer Showings** (`TracerShowing`, a director lever, default 1). On each change of look a
stream of the track's seed draws whether the tracers are the look for that showing: 0.1 of
looks on calm music up to 0.25 on fast, by the shown pace (0.3 to 0.8). Per showing it draws:

- **how many**: the tracers' share, 0.0005 to 0.03 of the flock, even in its logarithm, in
  place of ADR 0434's share by pace; never more than its slowest music's default;
- **how long**: the tracer's lengthening (`Tracers.longer`, 3) times 1.5 to 3, under the
  same 48-pixel cap;
- **what color**: a hue of their own (0.45), white (0.3), or the palette's (0.25);
- **the body under them**: its light down by 0.4 to 0.6, the tracers' line light
  (`Tracers.light`) up by as much, so the lines keep their light over a dark body;
- **monochrome**: half the showings turn the palette to mono (`LookDirector.usePalette`)
  as they grow in, unless it is mono, tracer fire or the melody's already.

The strobe is left to the look (`LookFrame.strobe`), which allows it as before.

A showing grows in over a bar and a half, at least 2 s, holds through the look and falls back
at the next change of look. A showing drawn while one is still in waits until that one has
fallen back, so no drawn value changes while a showing is in. Everything is set through the
director's values (`Direction.tracers`, `Direction.light`) and a frame the renderer reads
(`Direction.tracerShowing`): the length and light go into the tracers' uniform; the tint
takes the spare `lines.zw` lanes, read by `tracerTint` in the streak's color, behind a
branch on its share. The uniforms don't grow.

At 0 no showing is drawn, the frame is empty, the lanes are 0 and the branch is skipped:
the director's pinned hash (`atPartShareZeroTheDirectorIsAsBefore`) holds with it at 0.

## How it sits with ADR 0434

0434 stands: outside a showing the share is still the lever to a power by pace, and fast
music has its fewest tracers. A showing never makes many tracers; it makes few, longer and
brighter, and darkens what is round them, which is the frame the owner liked. The slow trails
stay capped at the tracers' share, so a showing with few tracers has few trails.

## Alternatives considered

- **Raise Tracers on medium and fast music.** Rejected: the blur 0434 removed comes back.
- **Ease the drawn values between two showings in a row.** Rejected: a hue to white has no
  path; falling back first, as `EscapeStrands` does, keeps every value still while in.

## Consequences

- Open for the owner: every constant above is a first guess, unjudged on Acid Schroeder 0:57
  or a medium track; whether a white or hued line over a mono body reads as he meant.

2026-12-21: a showing drawn mono turns the palette to mono only where the track's cast holds
mono (rule 15, `TrackCastTests`), and when it falls back the palette eases to the one the look
had before, if still mono; the look's stored palette is the one the cast test reads, and the
picture mixes two palettes only, so an overlay was not available.

## Amendment, 2026-12-26: few lines are bright ones

Loud parts went nearly black under a showing: Don't Laugh 1:12 (seed 73), one line in 2,000 particles,
and Glob 2:25 (seed 114). A line was no brighter for being one of few, and the body gave up as much as
0.75 of its light. A line is now brighter as the root of how far its share is under 0.01, by at most 4
times, and the body dims by at most 0.6. Both stretches show about 1.3 to 1.5 times the light.
