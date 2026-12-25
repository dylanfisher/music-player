# 0466. Round 5's camera notes: the nudge and flip on a rise, one motion over the top

- **Date:** 2026-12-20
- **Status:** accepted; values decided by their builder for the owner to overrule
- **Amends:** [0343](0343-the-cameras-score.md) (the rise's family),
  [0446](0446-a-camera-move-is-one-turn.md) (one motion)

## Context

Phase 99, plan item 19, round 5's three camera notes. Liked, Between Kate And Naomi 0:54:
three small jumps on the beat, a big one on the fourth, again from a slightly different view,
"one idea, not a rule"; that is `nudgeAndFlip`, which `CameraPlan.families` gave only the peak
and the sections after it. Disliked, Gravitational Arch 0:02, "akwward and jerky": a look easing
in at 0.41. Disliked, Dutchwallpaper 1:18.7, "not a single smooth movement", no cause read.

**What the jerk was.** Replaying the director and the rig over a generated hard track, at a
track's start after another (12 seeds), the view's speed on seeds 5, 8 and 11 rose slowly and
then jumped: 0.4 to 1.6 rad/s within 0.6 s, the look 0.4 in. Taking parts away one at a time,
the jump went only with the look's `above` at 0 or with every framing off; the move layer,
the opening's moves and the glide were not its cause. A look that rises over the top eases the
eye toward the pole, while the formation's framing pulls it toward a view off the pole by the
shape's angle (0.7 to 1.1 rad). Past that view the framing pulls back, until within
`CameraFraming.singularityBand` of the pole it fades out and lets go at once: a stop and a jump.

## Decision

- **The rise may draw the nudge and flip**: one of four patterns its sections draw among.
  Only the hard tier runs sequences, so calm and medium music never show it.
- **A look over the top lets the framing go as it rises** (`CameraOverhead`): the framing's
  elevation and axis biases are scaled by (1 − above)², so they have mostly let go before the
  eye passes the shape's view, on the look's own ease. At the top the look looks straight down.
  With the director off the framing holds whole, as before (`overheadRelease` 0).
- **No fix for Dutchwallpaper**: over 120 s of calm generated music, three seeds, no move of the
  view turns back or rises twice within 2 s. The test stays as the guard.

## Alternatives considered

- **Time the opening's first move to the look's ease** (the brief's suggestion) — rejected: on
  seed 5 no move ran at all; the jump was the look's rise against the framing.
- **(1 − above) unsquared** — rejected: it still held 0.6 of the framing where the eye passes the
  view; the acceleration's peak fell 2.6 to 1.9 rad/s², squared to 1.4 (cubed 1.0, little more).
- **The nudge and flip on the medium tier too** — rejected: the medium tier runs no sequences,
  and its moves are paced slow on purpose (ADR 0446).

## Consequences

- A look with the above move on a framed shape now ends straight overhead, not the framing's
  view; the panel's camera with the director off is unchanged.
- The rise's draw among four, not three, moves every planned rise's pattern from its seed.
- **Dutchwallpaper, replayed 2026-12-25** from its map: no move was at fault. The view's distance and
  field of view wandered on the drift's clock, so hard music zoomed it in and out 11 times a minute.
  They take one slow wave each on the plain clock now (`Director.viewWander`): 2.8 times a minute.

- **The look round from inside, 2026-12-25**: its distance took the form's looseness as it came,
  which a field takeover letting go moved at full speed in one frame: a zoom of a third in a
  quarter second (112 to 132 log2 a second squared on the Standing map, 4 after). The rig follows
  the looseness on a 1.5 s spring.

## Tests

`CameraOneMotionTests` (no GPU): a look over the top on a framed shape rises once with the
release and twice without; a track's first 5 s after another rise once (mutation: the director
without the release fails); calm music's moves are each one motion. `CameraPlanTests.
theRiseMayTakeTheNudgeAndFlip`: some of 40 seeds' rises draw it, and with its pick hard music
plays it, medium and calm none.
