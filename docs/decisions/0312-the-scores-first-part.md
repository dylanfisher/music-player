# 0312. The score's first part: a stream per section, and what became of each event

- **Date:** 2026-12-13
- **Status:** accepted; the rest of the score (99v0e) is not built
- **Amends:** ADR 0249 (the song's plan), ADR 0246 (seeded picks), the recall of 99v-a

## Context

Phase 99, build-order item 14, slice G, 99v0e. Every look was drawn from the director's one
shared stream, which phrase events, clumps, comets and macro-events also draw from, so the look
a section got depended on how many draws came before it: one more event earlier, or a seek,
changed every later look (rule 5 held only for an unbroken play). And when the plan was made
again with the deep map, nothing said what became of the events it had planned, and a drop the
position crossed while the director was idle passed with no word.

## Decision

**Each section's look from its own stream.** A section's look change, a new look or a return
to its root's (the recall of 99v-a), draws from `SeededRandom(seed: trackSeed ^ 0x0312_5EC7 ^
key)`, the key the section's start in milliseconds times the golden ratio's constant. The
director keeps the track's seed (`trackSeed`) for it. The shared stream isn't drawn, so no draw
elsewhere changes a section's look, nor a section's look anything elsewhere. The look still
reads the look before it (the formation it avoids, the free flock's band), so a section after
a seek can still differ from one played into; it draws the same numbers.

**Keyed by section start.** The plan's fired events, and the one announced, are kept by their
section's start, not its index: the deep map's sections differ from the first part's on 16 of
the corpus's 30 tracks, and a score laid on them must not lose its place.

**Outcomes.** When the plan is made again with the deep map, each event of the old plan still
ahead and not fired is `kept` at its time, `nudged` (by how much, later or earlier), or
`dropped` (a fake now, or none there), matched by its section's start; the log says "score:
drop #2 dropped, 1 kept". An event the position crosses while the director is idle is
`skipped`: it fires nothing then or later, as before, and the log now says so. We let it pass
rather than fire it late: a drop a bar late reads as a mistake.

**A plan arriving mid-song** joins as before: the beat clock eases to its grid (ADR 0299), a
map in the first look's ease re-aims it (ADR 0300), the build eases to its preparation, and a
section's look change eases over its look time.

## Consequences

- The section looks of every mapped track change, once: they come from new streams. The
  corpus's baselines and pictures move with them.
- Not built, and the score's rest: a role for each section in the arc; the large gestures
  budgeted over the song by rank and surprise (a fake drop already fires nothing, 99v-a); builds
  prepared from their tension cues; the ending from `fadeStart` and `lastChord`; the lead voice
  per section, which waits for the layers (99v0c) and `LeadVoice`'s plan; a seek easing to the
  sought section's planned look, which needs the look laid out before it plays; the score as a
  value laid once per map (`Score.lay`) with a same-seed equality test; the corpus sheet's score
  beside the marks. `TrackReading`'s rows (ADR 0311) are the roles' input.
