# 0501. A snare barrage at a peak

- **Date:** 2026-12-21
- **Status:** accepted

## Context

Phase 99, plan entry 4d, round 9. The owner, at Lightning Bolt's "2 Towers" 5:17: the snare
"at the big swells ... should really push a drastic and massive hit when appropriate ...
sometimes ... consecutive comet hits ... the snare is just smashing comets over and over the
form, for a number of bars"; 5:32, the climax. At Squarepusher 2:58 the director should know
"when a drum fill and breakdown is building up or going down" and move fast and jarring with
it. A comet came only on a phrase's downbeat of intense music, a surge or an unclump, and
rule 8's cadence holds new moves off on a burst or comet, so the snare never threw two in a
row. ADR 0494 split long sections, so a swell's top is now a part of its own.

## Decision

**Snare Barrage** (`SnareBarrage`, a director lever, default 1). A peak is a map section in the
top quarter of the track's range of section intensities and above the section before it. A
stream of the track's seed, highest peak first, gives each peak a chance of 0.5 times the
lever to draw a barrage of 2 to 8 bars, at most two a track, or half its peaks where peaks
are half its sections or more. In a drawn peak, from its first heard snare, every heard snare
throws a comet of the top of Phrase Comets' range (2), the first two at 0.55 and 0.8 of it,
until the drawn bars pass or the section ends. Each comet takes a place in the ball and a
way drawn from the same stream; a way within a cosine of 0.3 of the last is mirrored away
from it, so no two in a row cross alike. The renderer starts it on that path
(`FlockEvents.startComet(size:path:)`); no shader changed. While it runs the snare leads the
budget of answers (`AnswerBudget.step(leads:)`).

**How rule 8 is waived.** The barrage's comets don't wait for a phrase, a surge or the comet
intensity, and a burst's or a comet's hold doesn't stop them. They are thrown late in the step
(`stepAnswers`, before the budget), after the camera, the takeovers and the drums' waves have
read this step's events, so a barrage comet holds nothing else back: the director's own comets,
bursts, cuts and shapes keep rule 8 as before. None on the director's own comet, nor idle.

**The fill's slope.** `BreakIntensity` reads the density's change a bar, -1 to 1 at 0.4 a
bar, eased over a bar, which smooths out single hits (`fillSlope`, behind Break Intensity).
The hardness the camera's tier and the edge's hold read (`partHardness`) is the break's leaned
by 0.15 times it: a building break turns the tier hard sooner, one falling away relaxes it
sooner, through the tier's hysteresis. No camera move answers a hit.

At Snare Barrage 0 and Break Intensity 0 the director is as before, bit for bit
(`PartTraitsTests.atPartShareZeroTheDirectorIsAsBefore`).

## Alternatives considered

- **A barrage on every peak** — rejected: the owner said "when appropriate" and "sometimes".
- **Reading the peak live, from the level or the break's density** — rejected for now: a
  swell's top in a loud, steady track barely moves the live level, and the break's density
  misses a straight backbeat like 2 Towers'. Without a map no barrage is drawn.
- **Lifting rule 8 for the snare** — rejected: the cadence keeps the director's own events
  apart; only the barrage, which the owner asked for, goes past it.
- **The renderer's own random path** — rejected: two draws in a row could cross alike.

## Consequences

Unjudged on 2 Towers 5:17 and 5:32 and Squarepusher 2:58: the top quarter, the chance, bars,
ease-in, the slope's span and lean are guesses. With two comet slots, a snare faster than a
comet's crossing (1 s) replaces the oldest.

Amended 2026-12-22 (plan entry 4d): the slope now paces the changes too (`BreakPace`). A share
rises over a beat with the density, while the slope is over 0.15 (whole at 0.4), and falls
over 8 beats once it isn't. At 0.15, 0.35, 0.6 and 0.85 of it the camera takes the next bar of
one more row (`CameraPattern`, `.breaks`): an arrival a bar, a jump a bar, two, one a beat,
which is as fast as nudge and flip already is. The look changes one axis every 16, 8, 4 and 4
beats, eased over a quarter of that, and the formation's showing goes on, or each change would
hold the camera for 9 beats. All of it lands on the clock's beats, never on a hit. It holds
only on the hard tier, waits for rule 8 (but for the gathering to its own top) and an
opening, gives way to a build that counts to a planned drop, and ends a stay. A mingle or
takeover still holds the look, so only the camera answers there. At Break Intensity 0 it is
off. Unjudged; all guesses.
