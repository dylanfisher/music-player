# 0413. Harder kicks for 16 beats after a drop

- **Date:** 2026-12-16
- **Status:** accepted

## Context

Phase 99, item 23, part 3. The owner's snapshot on "Bushido" (34) at 65.3 s: "right after a big
dubstep drop it would be nice if the bass kicked even harder and the particles were pushed even
more, for ~8-16 beats after or so". Two things held the kick back after a drop:

- The drop's kick (`dropKick`, the floor under `Direction.kick` where drops matter) decayed over
  one beat, and the kick then followed the dynamics' `drive`, which takes about 5 s to rise
  after a quiet build: on 34's corpus timeline the kick read 0.34 half a second after the
  burst at 55.1 s, then 0.11 to 0.16 over the next 3 s, and passed 0.5 only about 12 beats on.
- `stepDrumWaves` keeps the kick's wave, the snare's twist and the hat's sparkle out for
  `CameraCuts.afterBurstBeats` (8) after any burst (rule 8).

## Decision

**`AfterDrop`**, started by a drop's burst only (an entrance's or a macro-event's isn't one),
at the drop's kick as before (`heavy · min(size, 1)`). Its share falls from that size to 0
over 16 beats, smooth at both ends (rule 4), half at 8 beats.

- **The kick's floor** is the share: `Direction.kick` is at least it, so the decay that took a
  beat now takes 16.
- **The kick's forces** are lifted by `1 + forceLift · share`, `forceLift` 0.5: the kick's
  wave push, the thump push and the kick group's shocks (`kickWavePush`, `thumpPush`,
  `shockKick`), on the orchestrated values, which `Direction.value(of:)` holds in their
  ranges. The kick's speed allowance and the snare's and hat's strengths are not lifted.
- **The kick's wave** comes back `waveBeats` (2) after a drop's burst, not 8, while no other
  burst has come since. The snare's twist and the hat's sparkle keep the 8 beats, and a burst
  of another kind since the drop holds the wave the whole 8 again.

The strengths are directed values, as their neighbours (`dropLedBurst`, the orchestrator's
`dropLift`) are. The state lives in `AfterDrop.swift`: `Director.swift` stands at the size
check's limit, and the drop's kick it replaces took one stored value, one assignment, one decay
and one read there.

## Measured

34-caspa-bushido, the drop's burst at 55.1 s (140 BPM, a beat 0.43 s). The director's kick on
the corpus timeline:

| s | 55.5 | 56.0 | 57.0 | 58.0 | 59.0 | 60.0 | 61.0 | 62.0 |
|---|---|---|---|---|---|---|---|---|
| before | 0.34 | 0.11 | 0.14 | 0.16 | 0.31 | 0.46 | 0.61 | 0.69 |
| after | 0.83 | 0.80 | 0.68 | 0.52 | 0.34 | 0.46 | 0.61 | 0.69 |

From about 9 beats on the dynamics' own kick is above the floor. The kick's wave push at each
wave: 0.98 before and 1.19 after at 58.6 s (8 beats), 1.02 and 1.11 at 59.9 s, the same from
61.6 s; the thump push 1.07 and 1.30, 1.09 and 1.20. On 34 the first wave still comes at
58.6 s: the drop's macro-event (condense to a sphere, compressed for the drop) holds the flock
until then, and the kick's wave gives way to it as before. On `SongPlanTests.dropMap`, with no
macro-event, the first wave comes 3 beats after the drop (the first kick after 2).

## Consequences

- `AfterDropTests` hold it: the share's fall (fails with the old one-beat decay), only a drop's
  burst shortening the wave's hold (fails if any burst starts the share or a later burst keeps
  the short hold), the forces' lift through `stepDrumWaves` (fails without `liftAfterDrop`),
  and on the planned drop the wave back from 2 beats and before 8, and the kick at its floor
  (fails with the wave held 8 beats, or the floor left out of the kick).
- No test pinned the kick's wave out for 8 beats after a drop. `HeardSnareTests`'
  `theDirectorsTwistFollowsTheSnareAndStandsDownForABurst` is unchanged and passes.
- A raised kick also raises what follows it: the kick's wave size, the light's pump on the
  beat. Over the 16 beats after a drop the frame pumps harder.
