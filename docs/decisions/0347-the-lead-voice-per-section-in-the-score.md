# 0347. The lead voice per section, in the score

- **Date:** 2026-12-14
- **Status:** accepted
- **Amends:** ADR 0271 (a lead voice), ADR 0313 (the score laid as a value)

## Context

Phase 99, build-order item 14, slice G, 99v0e, the part left: the lead per section. Rule 12
asks for one lead a channel, chosen per section. `LeadVoice` (99u2) chooses live: at a section's
start, the first driver in its table's order (piano, motif, melody, riff, sweep, key, layers,
accents, surge, timbre) over its floor. The order is one for every track and section, so the
melody takes the hue from the key in every section where both are sure, though the map already
knows where the voice sings, where a piano plays alone, and how sure the key is.

## Decision

**The score picks.** `Score.lay` lays `leads`, one `LeadVoice.Picks` a section: a driver, or
none, for each of the hue, the shape, the orbs and the place. Each driver's weight in a section
is what the map hears there, 0 to 1:

- the piano, the voice and the synthesizer: the share of the section's seconds SoundAnalysis
  names them in (`SoundNames.heardShare(_:in:)`), the voice or the drums at least their share
  of the section that Music Understanding's layers call present;
- the key: the deep map's confidence in the key at the section's middle;
- the timbre: 0.15 on the hue, under the 0.3 a pick needs, as every sound has a warmth.

The piano and the melody (by the voice) weigh on the hue, shape and place; the motif (by the
synthesizer) on the shape and place; the key and the timbre on the hue; the layers and the
drums' accents on the orbs (by the drums). The riff, the sweep and the surge are heard live
only, so the score never picks them. To these the reading adds 0.25 times the share of the mix
whose kind values it (`TrackReading.Row.values`, read here for the first time): the voice for
the melody, the register for the piano and the melody on the place, the harmony for the key,
the texture for the timbre, the grid for the accents. The role adds 0.25: a solo to the melody
on the shape and place, the peak to the layers, and a calm part (breakdown, rest, drift) to
the key and the timbre on the hue, where it also leaves the orbs the director's own. A driver
needs 0.3; where several are within 0.1 of the most heard, the section's lead stream
(its look stream's seed with another salt, so no look changes) draws one. A section that
brings an earlier one's look back brings its leads back too. With no driver over 0.3 a channel
has no pick. The weights are unmeasured.

**The lead voice takes the pick.** A pick goes first in the table's order: where it is over its
floor it leads, at the section's start; and within the section, once it comes over its floor,
it takes the channel from another lead. That is a handover inside a section, which rule 12
otherwise keeps to the boundary or a lead that falls: the map says what the section is, and a
live driver is often first heard some seconds in (the piano's confidence starts at its first
struck note). A pick under its floor leaves the channel to the order, as without a map. The
shares ease over 2 s as for any handover, and the pulls stand down around a burst, a takeover
or a drop's move as before. The log marks a lead the score chose "(score)", and a section's
line names its picks.

**Only while planning.** The director hands the lead voice the picks of the section the plan's
position is in while it plans from the map; with no map, or Plan from Map off, no picks, and
every lead is chosen as before.

## Consequences

- Leads change on every track with a stored map where its sections hear a piano, a singer,
  a synthesizer or a sure key; without a map nothing changes.
- The voice gate (99w2, 99w3, item 16) adds a voice driver; it will take the melody's weight
  from the voice layer.
