# 0321. The voice figure

- **Date:** 2026-12-13
- **Status:** accepted

## Context

99w4 asks, once the voice is gated, for a voice figure: a share of the particles gathering
while a voice is sure and dispersing in the gaps, swelling with the syllables and shimmering
with the vibrato (the 99w spec, section 3). The research note reads it as a force field with an
organic edge, not a shell round a point (organic, not drawn), and rules 12 to 14 give the
voice's pitch one meaning, `PitchMap`'s height. ADR 0320 left the detector with known false
alarms; ADR 0324 gates it by the map's sound names.

## Decision

**`VoiceFigure` (Choreography) decides when, from the detector.** On once the confidence has
held over 0.6 for 0.5 s, off once it has held under 0.35 for 1 s, so a flicker neither starts
nor ends it and a phrase's gap under a second keeps it; its weight eases in over 1 s and out
over 1.5 s, faded in with the track, and is 0 exactly once under 0.001, so the steer pass skips
it again. Untapped, no voice. The point circles the flock's middle at 0.3 of its radius once in
30 s, at the height `PitchMap.side` gives the voice's pitch times 0.6 (the melody path's rise),
eased over 0.3 s and held while no pitch is tracked. The syllables and the vibrato are eased
over 0.15 s.

**`FlockVoiceShaders` gathers by a force (rule 17).** 12% of the particles, by their own
number and apart from the melody path's 4%, spring at 12/s² toward places of their own in a
ball round the point, 0.3 of the flock's radius, swollen by up to 0.6 of itself by the
syllables; each place breathes in and out at 6 Hz by up to a quarter, at a phase of its own, by
the vibrato. Two uniform lanes at the struct's end, `voice` and `voiceShape`. With the weight
at 0 the steer pass doesn't call it.

**A panel lever, Voice figure, default 0.** The detector alone false-alarms on centred
instruments with vibrato (ADR 0320), and the gate (ADR 0324) needs a stored map with names. The
figure stays off by default until 99w2c's figure (ADR 0323) is read; at 1 it runs on the gated
detector, or the detector alone where the map has no names.

Not here: the voice leading the hue and the place (rules 12 to 14) is a `LeadVoice` driver,
after the gate's figure; the spec's "not during a burst's first beat" is left out.

**Stills** (`VoiceStereoStills`, `.build/item16/round2/voice-*.png`, on above off, 300k
particles at 1920 by 1080, from each track's cached features with its own seed). The detector
seldom holds a voice on the corpus: over 5 s windows its share of frames at 0.6 or over is 0
everywhere on Billie Jean (14), Gangsta's Paradise (09) and Ed Rush's Mystery Machine (23), and
reaches 0.23 only once on Inner City Life (18, at 110 s). So on Billie Jean at 70 and 90 s the
figure never comes on (weight 0, both lanes 0), and on and off differ only by the corpus
render's run-to-run noise (the same shot drawn twice differs by its GPU atomics). On So What
(15), the instrumental, it stays off at 122 and 125 s, as it must. On Inner City Life it comes
on after 112 s and is at weight 0.57 at 115 s, but the frame on and the frame off don't show a
cloud the eye picks out of the field at a glance: the on frame's upper mass is brighter, which
the run noise could also give. The figure works as wired, but on real mixes the detector, not
the figure, is what keeps it from showing; 99w2c's run (ADR 0323) measures that.

## Consequences

- Tests: `VoiceFigureTests` (`aVoiceMustHoldBeforeTheFigureComesOn`,
  `theFigureHoldsThroughAGapAndGoesWhenTheVoiceDoes`,
  `anUntappedVoiceIsNoneAndAHigherVoiceSitsHigher`), `VoiceGatherTests`
  (`aShareOfTheFlockGathersRoundTheVoice` on the GPU, the wiring test
  `aSungVoiceReachesTheUniformsThroughThePanel`), each failed under its named mutation.
- The uniforms grow by two lanes.
