# 0465. Answering the map's pulse stretches and the acid line's filter

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

The owner, 2026-12-19: "we need to make sure director is taking advantage of information
available". Plan item 32's audit found two readings nothing answers. The deep map's pulses
(`DeepMap.pulses`, ADR 0274) are stretches of sidechain, gate, tremolo, wobble and a Reese
bass's beating, each with its rate, period, depth and confidence. The live acid tracker (ADR
0261) gives the filter's frequency and sweep velocity, and only its resonance was read; in
round 4 the owner heard Alphawave's TB-303 line at 6:21 "picking up intensity" and the picture
did nothing with it.

## Decision

Two levers on the director's panel, both 0 by default, each a struct the director steps once a
frame after the accents' lift (`Director.stepAnswers`):

- **Pulse Answer** (`PulseAnswer`). The most confident stretch at the map's position, at least
  0.5 sure, answers at its own rate (a beat-locked one on the locked clock's beat), as deep as
  its depth over 9 dB. A sidechain, gate or tremolo drives the breath's force (ADR 0357) and
  takes it over from the beat: over the first half of a one-second ease the beat's breath
  shrinks to nothing, over the second the pulse's grows from the same rest, so the two are
  never summed (rule 12). A wobble or beating swings the flow's strength, up to half of it
  each way. A new stretch waits for the last one's answer to ease out.
- **Acid Rise** (`AcidRise`). The filter's frequency, pushed on by half its sweep, times how
  far the resonance stands out (0.15 to 0.4), eased over a quarter second, multiplies the
  director's light by up to 1.4 and lowers its white-hot threshold by up to 0.15.

Both scale values the director already directs (rule 7) and change only forces and light
(rule 17); neither moves the camera. `Direction.answers` holds both for the panel's markers.
At 0 the output is as before: `atPartShareZeroTheDirectorIsAsBefore` keeps its pinned hash,
with the marker field left out of its text while it is 0.

## Alternatives considered

- **Add the pulse to the beat's breath** — rejected: two timings summed on the body's swell
  read as neither (rule 12). The handover through rest keeps one.
- **Answer a sidechain through the light pump** — rejected: the light pump already lands on the
  heard kick, which a sidechain ducks under, so it would change nothing visible; the body's
  swell is the channel the kick's pump does not already own.
- **Move the bass's place for a wobble** — not now: no single directed value is the bass's
  place; the flow's strength is a force on each particle, so the flock sways unevenly.
- **Tighten the body with the acid rise** — not now: the light and the white edge read the
  rise without moving the form's framing.

## Consequences

- The pulse's answer is only as good as the map's confidences, unchecked on real maps.
- A 16th-note gate (about 8 Hz) swells the body faintly: the breath caps its speed by its beat.
- The light pump on heard kicks keeps the beat's timing during a stretch.
- `SweepReading`'s extent, cycle, prominence and bass pitch stay unread.

## Amendment, 2026-12-20: Acid Rise answers by texture and hue (plan entry 4a)

The owner: "is there more we can be doing with parameters like 'acid rise' so that its not
just making it brighter/whiter?" An opening filter changes a line's texture, not its loudness.
Under the same lever, still 0 as before, the rise now:

- **Texture.** Scales the flow's noise scale by up to an octave and its speed by up to double
  (`flowScale`, `flowSpeed`, the values the director sets by the mids and pace), within their
  ranges, eased over a second. `SweepReading.extentOctaves` sizes the swing: half for a still
  resonance, whole for a sweep of two octaves in two seconds. The cycle stays unread.
- **Hue.** Pulls the base hue toward where the filter is on the timbre's wheel
  (`Colorist.hue(warmth:)`, blue closed to orange open, through magenta), by the rise, after the
  lead voice has set it.
- **Light.** Gains up to 1.2 times, not 1.4, and the white-hot threshold falls by up to 0.15 in
  the rise's top third only. A synth swell has the same light and white since
  2026-12-22 (ADR 0468's amendment); each channel takes the larger of the two answers, never
  their sum (rule 12).
- **Strand.** While the line's resonance is heard, it takes the melody's path (99v-c): the
  path's point rises with the filter (`MelodyPath.point`), and the path's 4 % of particles
  follow it. The melody's weight eases to nothing over the first half of a one-second ease,
  then the line's grows from nothing, as Pulse Answer hands over the breath, so one height
  means one voice (rules 12 to 14). `Direction.acidPath` tells the renderer the weight is Acid
  Rise's already, so the panel's Melody path, 0 by default, doesn't hide it.

Rejected: a second strand force in the steer pass (a kernel change and a second meaning for
height beside the melody's path); the line's pitch for the strand's height (the tracker's
resonance moves with the filter, not the notes, and the bass's pitch under it is unread); and
roughening the edge by the resonance, which waits for entry 4's jagged patches.

## Amendment, 2026-12-25: a quick pulse swells in lumps (plan entry 4z)

The owner, on Spectrums at 3:09: the "little bulging forces pushing out from the center aren't
strong enough". They answer a 4 Hz tremolo. The budget of answers (ADR 0482) held its share under
the half at which it took the breath over, so under a kick it was never drawn; without one, the
speed cap left the body 2 % of swell. Now:

- **The handover is apart from the size.** A held-back pulse still takes the breath over whole.
- **The budget leaves it 0.7** where the pulse is sure and deep and the music hard and fast.
- **Lumps** (`Direction.pulseLumps`). What the cap takes from the body goes to small lumps near
  its middle, all in one phase, over every second pulse or slower so that they ease. Hardness,
  pace and calm size them: calm, soft or slow music has none, nor does a pulse of 0.6 s or more.

Rejected: raising the cap, as a whole body swelling 4 times a second flashes; and a new lever, as
this is Pulse Answer's own swell.
