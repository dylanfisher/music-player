# 0645. A section moves pressures before the form

- **Date:** 2026-12-26
- **Status:** accepted, judged on logs and strips only; builds on [ADR 0639](0639-a-form-that-spreads.md) and
  [ADR 0629](0629-tempers-the-particles-hand-on.md)

## Context

The owner wants "less predefined shapes and looks, and more interchangeable emergent behaviors that continue to
produce new and unique and surprising results", and a scene that morphs rather than one that changes "into a new
shape quickly". Every section's change drew a new formation out of 22, however little the music had turned, so a verse
that went on almost as before still got a new shape (plan entry 39 C).

## Decision

**A section's change moves what the flock already answers, and a new form is one of the things that may come**
(`ScenePressures`).

- **Eight pressures:** how many leave the body, how often a temper is given, Local Order, the spread, the light,
  the hue, the bass's share of the body, and a line's and the voice's. Each moves within the range the director
  already used, and none loosens the body's hold.
- **Each section has a place on them,** laid from the map and the track's seed alone, so a seek finds the same. The place
  moves from the last one as far as the music turned: the distance between the two sections' intensity, low bands,
  onsets and parts. Which pressures move, and which way they go as the music rises, is by the track's own leanings and by lot.
  Only the light has a sign: a louder part is never the darker for it. A section that returns has its first hearing's place.
- **A new form is offered by chance,** `1 - exp(-k(turn + 0.35 owed)^2)`, with `k` drawn for each track. `owed` is how
  far the music has turned since the form came in, with four minutes counting as a whole turn. So a small turn mostly
  keeps the form, a large one mostly offers one, and none is on a count.
- **Which form** is still the style's relay, the kept looks and the cast to say. Where none is offered, the look's other axes may
  change: a returning section takes back its own, another moves one, the likelier the larger its turn.
- **A free look isn't kept.** It is no form, and changes at a section as before. When its time is up it may go
  back to the form it came from.
- A drop, an entrance, a quick change, a seek and a form the panel holds keep their own answers.
- With no map, the same is asked every 64 beats and at the phrases of hard music, against how the part was when last asked.

The lever is Scene Pressures, default 1. At 0 nothing is laid or drawn, and each change draws as before.

## Alternatives considered

- **A place drawn for each section by itself** — rejected: neighbors would differ as much after a small turn as after a
  large one.
- **A free look kept as a form is** — tried: its time ran out a little later instead, in the bars before a drum break,
  and the change took the place of six of the break's nine camera jumps on four seeds of five.
- **A threshold on the turn** — rejected: the same songs would keep and change at the same places for every seed.
- **Raising the free looks' aims** — left out: free looks have too few edges of their own yet (ADR 0454, ADR 0614).

## Consequences

- On whole songs a hard track shows about a third fewer forms (12 to 8, 22 to 17), and one stays up to 2:42. A calm
  one with few sections hardly changes.
- Where the music hardly turns for minutes, little moves, and only `owed` brings a form.
- The tests of the cadence of changes run with the lever at 0 (`TuningValues.everySection`).
