# 0487. Each drum its own verb

- **Date:** 2026-12-20
- **Status:** accepted

## Context

Round 7 (plan item 99, entry 4), Shackleton 0:43: "it would be nice if they could be
reflected in different ways (not just flashes of light), it could be particles (or swimmers)
shooting off, exploding (fast or slow), color, etc". The analysis tells the kick, the snare,
toms, claps and crashes apart, but before this change: the kick threw its wave and started
the flash; the snare swept and started the flash; a tom threw pieces of the body round a
fill (ADR 0475); a clap lit the form's edges wide (ADR 0475); a crash washed the body's
light and whiteness and let it out through the release throw (ADR 0471); the hats sparkled.
Four of the five answer with light.

## Decision

`DrumVerbs` gives the kick, the snare, a tom, a clap and a crash one verb each, a permutation
of five drawn from the track's seed, so a track keeps its pairing, two tracks differ, and no
two drums share a verb. Each verb scales a channel the director already directs:

- **light**: the drum's own light as before; a tom, which had none, starts the flash.
- **burst**: a shock from the low orb, half a burst's at a whole hit; a crash on its onset.
- **bloom**: the orbs' pull let go by up to half, rising over 0.35 of a beat and drawn back
  over 1.5 beats, so the body swells under its own forces.
- **thrown**: the build's release throw, 0.3 of a drop's, each particle its own way, rising
  in 0.06 s and falling over half a beat.
- **hue**: a turn of the base hue of up to 0.08 of the wheel, a seeded way, easing back over
  a beat, by the hue's free share, so a hue a lead owns doesn't move.

A drum on a verb other than light gives its light way: the kick's and the snare's flash, the
clap's lit throw, the crash's wash (eased over 0.25 s). The motions stay: the kick's wave and
the snare's and the toms' throws. A crash on a lasting verb is followed as it rings. Hits
come after the director's gating (none near a burst, rule 8) and carry the budget's shares
(ADR 0482). Behind Drum Verbs, default 1; at 0 the director is as before, bit for bit.

## Alternatives considered

- **Replace each drum's whole answer with its verb** — rejected: the kick on a hue step would
  lose its wave, the pulse every look is built on. The owner's note was against the light.
- **Give the hats a verb too** — rejected for now: on the sixteenths every verb but light
  would run all the time; they keep the sparkle.
- **The swimmers' shoot-off for thrown** — rejected: it shows only on a look with swimmers
  out, and it already answers kicks and snares there; the release throw works on any look.
- **The director's burst for burst** — rejected: it sets the event cadence, a new look and
  a hue jump; the shock is the burst's push alone.

## Consequences

Each track's drums read differently, and the light on a hit is rarer. The bloom shares the
orbs' pull with Swell Answer, both scaling it, and the hue step rides on the director's hue
as its jump does. Unjudged live: sizes and timings are first guesses.
