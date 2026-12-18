# 0449. The audition holds the director, rolls fast and says what it did

- **Date:** 2026-12-18
- **Status:** accepted
- **Amends:** [0447](0447-auditioning-looks.md) (G is the major roll, R the minor; a key's look
  eases over a beat; A turns the mode on and off in place of L; Far Roll Step is gone),
  [0448](0448-two-slots-and-the-middle.md) (the director holds still for the whole mode)

## Context

The owner, 2026-12-18, after slices 1 and 2: in the mode "the director stops changing scenes
and major parameters"; he rerolls "major and minor" parameters; a label at the top left names
"the scene and overview of parameters"; rolls "use the fastest ease/transition"; and the mode
has "a way to enable/disable it". Slice 1 held only the look's six axes, through the panel's
fixed look. The director still ran each change of look it was due, its axes held to the fixed
ones: each counted as a change, and the piano's form, the snare's spray, target and parts, its
travel, the swimmers and the pulse's period draw again on every change (`looks.changes`).
Macro-events and field takeovers, which take the picture for one to three phrases, started
as before. R moved the brightness law, the orbs' arrangement and count with the numbers.

## Decision

**While the mode is on the director changes nothing of the look on its own**
(`Director.audition`, `LookDirector.auditioned`): `changeLook` returns false for every reason
(section, phrase cut, drift, burst, drop, gather, share, recall, contrast, a new track,
`CameraStay`), so `looks.changes` stays and what follows it stays; the opening's re-aim waits
(`reaimOpening`); no macro-event (`Director.step`'s chance) or field takeover (`stepField`)
starts. Kept running: hits, bursts, comets, a planned drop's burst and its move (a drop's
compression is that burst's, a bar long), hue and colour accents, the camera's cuts and
shots within the held camera move (they answer the beat, and the move is the major), the
swarm's mood and the ambience (eased, music-led), and the orchestrator's wander and section
lifts around the rolled base (rule 7). There is no scene apart from the look: the Scenes style
is today's director and the evolving style (item 25) isn't built, so G has nothing more to roll.

**G is the major roll, R the minor.** G changes the formation, the palette or both, always one,
then the camera move (30%), the brightness law (30%), the orbs' arrangement (25%) and count
(25%), and no number; R moves three numbers by Roll Step and never an axis. One seed gives one
sequence. Far Roll Step, which only G's numbers used, is removed.

**A key's look lands over a beat**, N's ease (`LookEase.handBeats`): the fastest eased change of
look the director has (a hard track's phrase cuts are floored by Look Ease, a burst lasts Burst
Scatter Time, 3 s, and a comeback two beats). R, G, Left, Right and a recall ease numbers and
axes over it, unfloored; the scroll's share keeps its 0.25 s ease and leaving its bar.

**A** turns the mode on with no roll, the director's look and the panel's numbers held as they
are, and off, as L did; L is free again. R, G and 1 to 9 still start the mode. The tuning panel
shows no switch: its rows are `Tune` values, and the mode's state lives in the frames.

**The label** (`LookCaption`, `CaptionFade`): monospaced small white text under the stats
line, whole for 3 s then faded over 0.5 s on the frames' clock, shown only where looks are
auditioned, never key focus, and outside the frames snapshots and keeps take from the renderer.
Line one is the scene, `Lattice · Ember · Orbit`; line two `roll 7 · minor: flow scale down,
trail length up`, `roll 8 · major: formation Helix, orbs 6`, `roll 3 of 7`, `A Alphawave 7:24 ↔
B Resist 1:32 · 40% · mingle`, `kept`; A gives `audition on · …` or `audition off · …`. Names
are the panel's: option labels and row titles lowercased.

## Alternatives considered

- **The fade by AppKit's animator.** The frames already report each display tick, so the fade
  follows their clock, which a test can give in place of the wall clock.
- **Keeping L beside A.** Two ways to leave; the owner asked for one switch.

## Tests

`AuditionHoldTests`, `LookAuditionTests`, `CaptionFadeTests`, and the label through the window in
`VisualizerWindowTests` and `TuningSnapshotTests`; the mutations are in the commit message.
