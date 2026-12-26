# 0601. A kick that leads the music

- **Date:** 2026-12-25
- **Status:** accepted; not yet seen live

## Context

The owner, on "Don't Laugh (Richie Hawtin mix)" at 1:54: "the kick drum in this song is so loud,
isolated, and brutal sounding i could see it reflected in the visual even more. just punching the
particles over and over would get repetitive, though". `LoneKick` gives way over a drive of 0.5, so a
kick in a loud part got nothing more, and nothing outside the body (ADR 0573, ADR 0578) answers one.

## Decision

**One measure of how far a kick leads the music, at any drive** (`BrutalKick`): the lows' own level, a
kick heard on nearly every beat and the track's hardness, less as hats, snares and claps, a voice or a
calm part fill it. One line beside it takes nothing away. It eases over seconds, with no threshold. The
lows tell most: over some twenty song maps they read 0.65 to 0.82 in the loud parts of most, and 0.91 in
"Don't Laugh". The few others over 0.85 have hats on every sixteenth, or aren't hard. "Wake Me", as hard
a track, reads 0.79 and leads by almost nothing.

By it the body's punch grows by up to 30%, more of the flock may leave the body, and the kicks are
answered by what is outside it (`BackgroundAnswers`):

- the outside flashes, no oftener than a drop's strobe (`DropVerbs`), the body as lit as before;
- some of the outside bursts outward and is drawn back before the next kick, by forces alone, in the
  strikes between the turns too (ADR 0591);
- its streaks reach back to where each particle was at the kick, and are gone 0.8 beats after it. Lasting
  to the next, with 80% of what may be outside let out and not 55%, they filled the dark round the body.

How likely each is drifts over bars, each at its own rates, and each kick draws against that. So they
mix, and 15 to 35% of the kicks get none of them.

Lone Kick scales all of it. At 0 the picture is as before.

## Alternatives considered

- **The tracker's kick strength as how heavy a kick is** — rejected as the measure alone: over five
  tracks' cached features it reads 0.1 to 0.23, near the same for all.
- **The body going dark while only the outside flashes, and a bar's strobe of the body** — both built
  and taken out: on "Windowlicker" at 2:14 the owner wrote "the flashing to black the main pixels isn't
  working well", and that the light should leave cell by cell. That is left to come.
- **A rotation of the answers** — rejected: the owner wants no menus or counters.
- **Telling the outside apart in the draws by identity** — rejected: they have none bound. Their place
  tells it, so a look that reaches past 1.2 body radii has its far parts drawn as the outside.
- **Longer streaks** — not possible as built: a tile's list holds no line over 90 pixels.

## Consequences

A view from inside the body, or one it fills, has little outside to answer, so there the kick is mostly
the heavier punch. With no map a voice or a line isn't told apart, and counts only by what it does to
the drums and the lows heard.
