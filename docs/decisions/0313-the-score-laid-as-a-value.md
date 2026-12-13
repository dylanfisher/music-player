# 0313. The score laid as a value, and a role for each section

- **Date:** 2026-12-13
- **Status:** accepted
- **Amends:** ADR 0249 (the song's plan), ADR 0312 (the score's first part)

## Context

Phase 99, build-order item 14, slice G, 99v0e. ADR 0312 drew each section's look from its own
stream, but the plan still worked out its times, roots and events inside `SongPlan.init`, beside
the state that follows the position, and nothing said what each section was for. 99v0d's
reading (ADR 0311) had rows of parts and events with no consumer.

## Decision

**`Score.lay(map:reading:seed:)`** lays the whole track once per map, as a value: each section's
beat-aligned start, its look time on sure bars, its root, the seed of its look stream (ADR
0312's, now laid here), the planned events and the fakes, and each section's role. `SongPlan`
holds the score and reads these from it; what follows the position stays in `SongPlan`. The
same map, reading and seed lay an equal score (`Score` is `Equatable`); another seed changes
every section's stream and nothing else. The director passes its `trackSeed`.

A section's look itself is not laid. It reads the look on screen when it comes (the formation it
avoids, the free flock's band, the track's cast), so it is drawn from the laid stream at its
look time. Laying the looks ahead would need the pickers to run without that state.

**Roles.** Each section has an arc and a part. The arc: `peak` is the largest event's section,
or the most intense with none; before it `opening` (the first) and `rising`; after it `after`,
and a last outro after it `ending`. The part is what the reading's top kind calls it, from its
row: a dance track's `build`, `drop` and `breakdown` by the map's kinds; breaks and bass's
`rest`; a song's `refrain` where a section returns or is returned to, `bridge` for one after the
first return that doesn't, else `verse`; jazz's `head` (the first and the returns) and `solo`;
ambient's `swell` where a section is louder than the one before, else `drift`; classical and
solo instrument's `phrase`. Specific parts are tried before the catch-alls (`verse`, `drift`,
`phrase`). A song's solo needs the lead voice (99u2), so songs name none. The general reading
names no part.

The roles are logged where a section is entered ("section 3 of 6: drop, intensity 0.95, peak,
drop"), and the gesture budget (ADR 0314) reads the row's events. They change no pick yet.

## Consequences

- No pick changes: the streams are ADR 0312's, laid earlier.
- The reading's rows have their first consumers. The weights behind the reading are still
  unmeasured (ADR 0311).
- 99v2e's camera score can lay itself from the same value, with a stream of its own.
