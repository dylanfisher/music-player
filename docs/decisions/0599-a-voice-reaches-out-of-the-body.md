# 0599. A voice reaches out of the body

- **Date:** 2026-12-25
- **Status:** accepted; not yet seen live

## Context

The owner, on a man singing with a guitar ("In The Pines"): "voice and vocals aren't really represented
very well yet". A voice was a soft ball of 12% of the particles that rose with the pitch. Its syllables,
vibrato and pitch were multiplied by the live detector's confidence, which seldom holds on a mix (ADR
0485), so they hardly showed where the map was sure of the voice. The gaps between lines were joined
over 6 s, so it never paused for one. And the part that reaches out for a lead line (`LeadPart`, ADR
0557) backed off while someone sang.

## Decision

**Where the map says someone sings, it is believed.** `VocalFeatures.open` carries the voice band's
level, syllables, vibrato and pitch with no confidence in them, and the figure reads those only where
the map's voice layer says so. Elsewhere it reads the old ones.

**The lines come from the map as it is stored** (`SungPhrase`). Its voice layer's stretches start and end
to a tenth of a second and keep gaps down to half a second: only the 6 s join hid them. Inside a line
the voice's band falling under a fifth of its loudest for 0.15 s is a rest too. So no track is
analyzed again.

**The voice takes the lead line's part** instead of having one like it: one `LeadPart`, given the voice's
tune while someone sings and the line's otherwise, so the two are never out for one tune. For a
voice it is a third narrower and a quarter longer than for a line, and takes swimmers too. Pitch bends
it, a held note stretches it, a rest lets it come home. The voice's old cloud gives up to 70% of itself to
it. The budget holds the other answers back for a voice only 40% as far as for a line, so the drums keep
their snap.

**The rest dims round it,** to 0.75 of its light away from the voice's part and up to 3 times it along the
part, as far as it is out: at 1.25 round its middle alone the whole picture only got darker. The flock
already draws together while someone sings (ADR 0279).

A voice that only speaks has none of this, by as much as it speaks alone (ADR 0598). It is
all under Voice Figure; at 0 there is none.

## Alternatives considered

- **A finer voice layer in the map**, not needed: see above.
- **The live band alone for the gaps**, rejected: a guitar or a synth goes on in the same band.
- **A second part for the voice beside the line's**, rejected: a sung tune would show twice.
- **A breath**, a force that drew the flock in unevenly for up to 1.2 s before a line, left out for now:
  the strips didn't show it. The map's stretches say when a line will start, so it can come back.

## Consequences

With no voice layer the detector's hold says someone sings. The voice's pitch is the
tune heard in the mix, so another instrument louder than the voice can bend the part. Syllables as puffs that leave a trail come after.
