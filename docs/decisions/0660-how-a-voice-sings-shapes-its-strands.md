# 0660. How a voice sings shapes its strands, and its rests make room

- **Date:** 2026-12-26
- **Status:** accepted, judged on strips of made-up singing, its readings measured on real voices; builds on
  [ADR 0599](0599-a-voice-reaches-out-of-the-body.md) and [ADR 0629](0629-tempers-the-particles-hand-on.md)

## Context

A voice reaches out of the body in strands, which follow its pitch and let puffs go. They look the same whatever is
sung, and a rest only takes them home (plan entry 31, A and C). Nothing in the analysis said how a sound is made, live
or in the map.

## Decision

**Two live readings of the voice's band, open and noisy, each from one end to the other** (`VoiceSound`). Open is
600 to 1,500 Hz against 180 to 520 Hz, where a wide mouth puts its first resonance, about a middle that follows the
last 6 s part of the way. Noisy is the share over 4 kHz, from half to nine tenths, as far as it is even within each
500 Hz. No vowel is named, and no map is made again.

**Set on four corpus tracks,** 130 s of each. The first bounds, from made-up sound, held "Billie Jean" and "Where Did
You Sleep Last Night" near closed (medians 0.12 and 0.07 where sung) and "One More Time" near open (0.80); now 0.39,
0.44 and 0.59, with a tenth of the time under 0.10 and a tenth over 0.84. An "s" leaves 1 to 15% of its power in the
voice's band, a snare's tail 20% or more: seven in "One More Time" peaked at 0.00 to 0.61 and now at 0.68 to 0.99, and
the snare of "Billie Jean", 0.68 to 0.98, at 0.31 to 0.64. "The Homeless Wanderer", a piano, has no voice layer, so none.

**They run out along the voice's part** (`VoiceManner`), each place 0.05 s after the one before, so a line is written
along its strands. An open sound, the more the longer it lasts, draws the particles to fine strands beside each other,
evenly along them, and the part gets up to 30% longer. A noisy one throws them off the strands at once, some bright and
the rest dim. A noise that goes on frays less with time, or a rough voice would be one long haze.

**They carry it off as a temper.** What was sung builds up, and after an amount drawn by chance the particles at the
part's end are given a temper of their own (`Tempers.Gift.isSung`): tight and slow for an open voice, loose and quick
for a noisy one. The rest is what tempers do: they part, keep with the like and hand it on.

**A rest makes room.** The body gives way where the next line will leave it, wider the longer the rest, up to an
uneven edge, and closes in 0.5 s as the line comes. So that the line goes there, the part's next place is drawn as
soon as the limb has let go, not as the line starts. In a long break the room fills again over about 8 s.

**All of it by how far the map says someone sings and the voice has the part,** so another instrument in the band does
none of it, and a talk (ADR 0598) hardly any. The forces are in the lead part's pass and touch only what is on the part or
in that room, never the body's hold as a whole.

The lever is Sung Shape, default 1. At 0 no force, light, draw or temper differs.

## Alternatives considered

- **The voice's own area of `Listening`** — not used: small pushes to an area can't be seen under the hits. How the
  strands lie, their light and the density can.
- **The temper alone** — not enough: what takes one leaves the part, so the line itself would look the same.
- **A mark for each particle** — rejected: the temper has no free bits, and the readings running along the part
  give the same for nothing.
- **Drawn to the part's own strands** — tried: it has one or two across, so they pulled into a knot. Three times finer
  they lie as a comb.
- **An open part that runs outward** — tried: it piled up at the grid's edge. Now it hardly runs.
- **A room three quarters of the part's width** — tried: nothing showed. At 1.2 times it does.

## Consequences

- A soft "s" is missed (two of seven in "Where Did You Sleep"), a loud snare still frays a little, and a guitar's low
  strings read as closed.
- The part's place on its limb is worked out once and shared (`limbAt`). The cost isn't timed on `mbp2021`.
- With Many Flocks at 0, or few let out in soft music, little is carried off.
