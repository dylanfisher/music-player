# 0485. The map's voice layer decides the voice figure

- **Date:** 2026-12-20
- **Status:** accepted

## Context

The voice figure (ADR 0321) came on only when the live voice detector held a confidence over
0.6 for half a second. On a real mix it almost never does: with `VoiceHold.onTheMix` on (ADR
0481), a partial corpus run held 0.9%, 2.9% and 0% of the sung frames on three sung tracks. The
map's voice layer (ADR 0279) already finds the singing and drives the layer answers, the
populations and the leads. The owner (2026-12-20): "why aren't we already taking it from the
track's map? that seems obvious".

## Decision

Where the track's map has a voice layer, the layer decides when the figure is on: on while
`LayerEvents.presence(at:).voice` is true at the track's position, off while it is false. That
is the presence the populations read, joined over gaps shorter than `voiceHoldSeconds` (6 s)
and moved to the bar lines, so the figure, the voice-enters event and the populations agree.
The weight still eases in over 1 s and out over 1.5 s. The detector's confidence and the sound
names' gate (ADR 0324) are not read there; its pitch, syllables and vibrato still set the
figure's height, swell and shimmer, and the height holds while it tracks no pitch.

With no map, or a map with no voice layer, the detector decides as before, the names' gate and
`VoiceHold.onTheMix` included. The Voice figure lever's default goes from 0 to 1; at 0 the
renderer draws no figure, as before.

## Alternatives considered

- **A new hold of about 2 s on the raw layer** — rejected: a second constant for the same
  layer, and the figure would come and go where the populations and the voice-enters event
  don't. Music Understanding reads the 4 to 5 s gaps between sung lines as the voice gone, so 2
  s would disperse the figure between lines.
- **Lowering the detector's thresholds inside the layer** — that is `VoiceHold.onTheMix`, and
  it is not enough on a real mix (above).
- **A switch of its own** — no: the layer replaces the detector wherever there is one, and the
  lever already turns the figure off.

## Consequences

Unjudged on real tracks. A stretch the layer calls present shorter than 6 s never brings the
figure on. A voice the layer misses gets no figure on a mapped track, even when the detector is
sure of it. `VoiceHold.onTheMix` now matters for the figure only on a track without a layer.
