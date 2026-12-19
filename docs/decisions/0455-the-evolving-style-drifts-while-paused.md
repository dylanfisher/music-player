# 0455. The evolving style drifts while paused

- **Date:** 2026-12-18
- **Status:** accepted; the pace and the snap's rate are proposals, for the owner to overrule
- **Builds on:** [0452](0452-an-evolving-style-over-the-looks-numbers.md),
  [0453](0453-the-evolving-styles-homes-and-returns.md),
  [0454](0454-the-evolving-styles-shape-relay.md)

## Context

Phase 99, item 25. The owner, 2026-12-18: "if i pause it, will the paused state keep evolving
while paused? it would be interesting if it just kept mutating while paused", then: "queue it
up with pace being slow to medium slow. values only at first. on resume snap back". While
playback is paused the renderer goes on drawing and the director on stepping, its clock
running, but with a map the held position begins no phrase, so the genome froze. The director
heard nothing of the pause: the renderer had the position's `playing` and didn't pass it on.

## Decision

**The signal.** `SongPosition` carries `playing`; each frame the renderer tells the director
(`Director.followPlayback`) before laying the genome over the panel's values.

**The pace.** Paused, at Evolving Style over 0 and out of the audition, the genome drifts
(`PausedDrift`): one step each 12 s (`stepSeconds`), eased over as long on the slow curve, so
it moves on without a stop longer than an ease's ends. A step is a quiet phrase's: four
candidates of one gene by 6% of its band, picked as a phrase's are, against the sharpness
floor of the music at the pause and toward the homes near the reading at the pause. Never a
drop's large mutation.

**Values only.** While paused the style takes no phrase and the relay no boundary, so no
formation or palette comes from it; the director's own picks are as they were.

**A separate stream.** The drift draws from a random of its own, seeded from the play's seed
mixed with the director's seconds at the pause, and works on copies of the recent genomes
and the away count. The style's genome, random, recent genomes and section memory are not
touched, so nothing has to be saved or restored, and after the pause the track does what it
would have done. The orchestrator's wanderers ease toward targets that depend on the values
they are given, so while the drift or the snap shows they step on the values with the
style's own genome (`EvolvingStyle.underneath`), and the drifted values are read over their
offsets; without that, the drift left a trace in the orchestrated values long after resume.

**Snap back.** On resume the drifted genome eases to the style's over N's beat
(`LookEase.handBeats`, the audition's key ease, about 0.43 s at 138 BPM), or over 4 s for each
whole band the furthest gene has to go (`Snap.perBand`) where that is longer, so no value
moves more than about half a band a second. Two minutes paused move a gene about a tenth of
its band, so the snap is the beat.

**Edge cases.** A new track while paused starts the drift again from the genome on screen,
with the new seed and homes. A seek while paused changes nothing: the style's own state
waits. The director switched off and on starts the style over, as it did. Entering the
audition ends the drift, as a resume does; the audition's values win over it anyway.
Before the style's first phrase there is no genome and nothing drifts.

## Alternatives considered

- **Saving the style and restoring it on resume.** The same result with a copy to keep in
  step with every field the style gains; leaving the state untouched needs none.
- **Drawing the drift from the style's random.** A pause would change every later step.
- **Stepping on the phrases while paused.** A paused track with a map begins none.
- **A cut back on resume.** The owner said snap; a one-frame jump breaks rule 4.

## Tests

`EvolvingStylePauseTests`: at 0 a pause changes no value nor direction; two minutes paused
at 1 move the genome more than 0.1, no value jumps in a frame through the pause and the snap,
and the relay chooses nothing; after the snap the genome, values and directions equal a run
of the same input with no pause, for pauses of 7 s and 45 s.
