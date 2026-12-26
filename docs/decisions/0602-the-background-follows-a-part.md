# 0602. The background follows a part of its own

- **Date:** 2026-12-25
- **Status:** accepted; not yet seen live

## Context

The owner, on "Lab Rat 3" at 1:34: "the background particles could also be interacting with the beat
subtly, maybe via color, or subtle shift in direction", and "maybe we use just some parts of the song
like a drum, or synth or voice, to differentiate it". What roams outside the body (ADR 0573, ADR 0578)
answered only what travelled out from the body's hits, so it said the same thing later and fainter.

## Decision

**What is outside follows the one part the body shows least** (`BackgroundPart`): the hats, the snares
and claps, a synth's line, a voice or a held pad. Each is weighed by how clearly it is heard, how far
the answers show it already (`AnswerBudget`'s shares) and a taste drawn from the track's seed. It stays
with one for at least eight bars, unless that one stops, and lets go before it takes another.

It shows it softly, in three ways that each come and go over 8 to 20 bars at their own rates: a turn of
its headings, a hue that crosses it from one side, a gathering and letting go. The turn and the
gathering are forces. A hit swells in over a tenth of a second, so none is a push, and calm music has
half of them. While a kick leads (ADR 0601) it lets go.

Lever Background Part, default 1. At 0 the picture is as before.

## Alternatives considered

- **Every part answered at once out there** — rejected: it would be the body again.
- **A part assigned to each mass** — rejected for now: the masses are few and often one is in sight.
- **Tinting in the draws by place** — rejected: the world's own kernel makes these particles' light, so
  it can tint them there without a cost to the rest.

## Consequences

With no map a voice and the snares aren't told apart from the rest, so it follows the hats, a line or a
pad. In a view the body fills there is little to see it in. The hue stays within a third of the wheel of the
body's and no brighter than the light it replaces: further round, it added up to white where hard
music's lines cross (2026-12-26). What is outside is mostly near black, so the hue on its masses shows
most.
