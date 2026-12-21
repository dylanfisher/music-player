# 0474. Each section's rhythm shapes the pulse

- **Date:** 2026-12-20
- **Status:** accepted
- **Default 1 since 2026-12-20**, the owner's decision
  ([ADR 0483](0483-the-new-levers-default-to-1.md)); 0 still gives the old picture.

## Context

The deep map reads a rhythm under each section (`SectionReading.rhythm`: four on the floor,
half time, breakbeat, two-step, tresillo, straight, no pulse) and its swing (ADR 0274).
Nothing in the director read them: the background pulse (ADR 0429), the director's low pulse
on the grid and the breath, ran on every beat, or every period, whatever the drums played.
The owner, 2026-12-19: "we need to make sure director is taking advantage of information
available" (plan entry 5, sub-item 5).

## Decision

`RhythmAnswer`, behind Rhythm Answer (0 to 1, default 0), shapes the background pulse from
the section playing, first in `stepAnswers`, so a sure pulse stretch (`PulseAnswer`) still
takes the breath over. Forces and light only (rule 17): the low pulse drives the light pump,
the low orb's onset and the thump, and the breath is the body's swell. No camera move.

- **Four on the floor and straight:** the reference, unchanged at any lever.
- **Half time:** the low pulse on every second period (every second beat at a beat), as deep
  as the period's own and fading slower; the breath over twice the period, 1.25 times larger.
- **Breakbeat, two-step:** the low pulse on a canonical pattern's kick and snare places in
  the bar, on-beat places whole and off-grid ones at 0.6. Where the drums tracker hears kicks,
  the heard kicks lead the low pulse as before.
- **Tresillo:** the 3+3+2 places (the one, the and of two, four), weighted 1, 0.8 and 0.9.
- **No pulse:** the low pulse and the breath fade out; the body drifts on its slow forces.
- **Swing:** an off-beat place lands late by the section's swing, a sixth of a beat at a full
  triplet for an eighth, a twelfth for a sixteenth.

The share eases over a bar, out and in again where the rhythm changes. The pattern repeats
in each bar that starts a period over a bar. Its state lives in `PulsePeriod`, beside the
breath's ease. `SectionReading.swing` becomes `package`; stored maps keep their shape. At 0
the director is as before: the marker is left out of `PartTraitsTests.text(of:)` while 0.

## Alternatives considered

- **Following each section's own hits** — the map keeps the rhythm's name, not the peaks it
  was read from, so the places are the pattern's. Keeping the peaks would change the stored
  map's shape and remake every map.
- **The camera's pattern per rhythm** — left for a later pass, with the camera's tiers.

## Consequences

Left: the camera's pattern per rhythm; heard snares don't pulse in a break; the reading's
confidence weighs nothing; checked only on generated maps (`RhythmAnswerTests`), not on real
tracks.
