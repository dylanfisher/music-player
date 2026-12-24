# 0574. The movement fits how fast and how hard the music is

- **Date:** 2026-12-24
- **Status:** accepted, unseen live

## Context

Three of the owner's snapshots on one day (round 21), all on movement:

- Scarlatti's K. 212, a solo piano, 0:13: "large bulges move one way, then another bulge close by
  moves another way. i don't like how jerky it feels ... make sure the movement logic is appropriate
  to the music". Each note of the left hand was taken for a bass line's and started a lump of its
  own (ADR 0542), three out at once within 0.33 s, each going another way. The size came from the
  bass against the track's own usual, which any track passes.
- Underfire vs. Negative's "Bios-Fear", 0:41: "way too slow and soft for a drum n bass with high
  bpm". The map finds no beat grid, and the live clock counts 93 BPM where the music is near 186.
- "One More Time", 1:00.7: "we went from some big hits to slowing way down all of a sudden". Its
  filter closes for 3 s before the drop, and the flock's top speed went from 1.16 to 0.69 in 1.5 s.

## Decision

**Bass notes are for a bass line.** Their size is also the more of the drums' usual strength and the
track's hardness, so a solo piano has none; the piano's own answers stay. A lump still out when the
next note comes goes on to that note's place over 0.2 s, 0.6 s in soft music, and no second one
starts beside it. The rise and fall are a little slower. A leading line's limb (ADR 0557) follows a
run of notes up to four times as slowly in soft music.

**Hard music counted at half its tempo feels fast** (`QuickFeel`). The clock at 83 to 97 BPM, a
hardness of 0.8 and six onsets a second make it whole, over 4 s. The forces and the flow then run 1.7
times as fast, a kick is 1.4 times as hard, and a change of look takes 0.55 of its length. The camera
doesn't go faster.

**The top speed falls slowly** (`SpeedFall`): up with the music at once, down over 3.5 s. In One More
Time's break it goes from 1.26 to 0.86 over 3 s, into the drop.

## Alternatives considered

- **Doubling the clock's tempo:** the kick lands on the counted beats, so the pulse and the drums'
  answers would ask for kicks that never come.
- **The bass notes at a lower level on every track:** drums and bass tracks want them whole.
- **No fall in a break before a drop:** the break should be felt, as a tension.

## Consequences

- Hard hip hop at 85 to 95 BPM with busy hats goes faster too. It has to be hard as well as busy.
- The bodies' pushes on a fast bass line turn about a fifth less a second than before.
