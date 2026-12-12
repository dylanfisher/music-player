# 0281. Mingling two looks in one flock

- **Date:** 2026-12-12
- **Status:** accepted

## Context

A change of look eases the blended look's forces from one look to the next, and a change
between two shapes wipes each particle from one shape's place to the other's at its own moment
(ADR 0260). Over the 1 to 4 bars of a change that reads as a cut. The owner, on 2026-12-11,
asked to "stretch out transition longer and play with the emergent behavior that would happen
mixing them" where the director marks no boundary, on the condition that it never looks like
"one set of particles is a completely separate drawing": "they need to allow flocking together,
so particles [can] swap between them". A prototype (branch `proto/look-mingle`) did that, and
after trying it the owner asked for it to be built, with the director to set its values from
the music.

## Decision

**A mingle gives each particle a side.** While a mingle runs, each particle steers by the old
look or the new one. Its side comes from its own phase on a triangle wave of a clock the
director turns: it is on the new side while the wave is under the blend's share, crossing over
a short smoothstep, so that share of the flock is on the new side and every particle keeps
crossing both ways, twice a turn of the clock. Only a particle's own forces follow its side:
its pace, its orbs' spin and attraction, its flow pull, the older formations' pulls, and its
shape's weight. In a change between two shapes, a particle's side also says which shape it
takes a place on, in place of the wipe; the shader finds the new look's slot by its kind and the
variant the director drew for it (`LookMingle.drawn`), never the old look's variant of the same
kind beside it. In a change between a free flock and a shape, a particle on the free look's
side is held by no shape: it flocks freely, where the empty slot would have stilled it.
Alignment and cohesion read the one density grid, so
the two looks shear through each other as one flock.

**Each side is a ratio to the blend.** The uniforms already carry the blended look; a side's
forces are its look's values over the two looks mixed at the share of particles actually on
the new side (`LookMingle.newSide`, the mean of the shader's side over even phases, which the
switch's ease moves off the blend's share). So the flock's mean force is the blend's, the
picture's character between the two looks is what the plain change would give, and the
mingle only spreads it over the particles. A ratio is capped at 4: near a mingle's ends a look
with few particles left would otherwise pull them many times harder than the blend, and there
the mean falls short of the blend for the forces that look has and the other lacks.

**What mingles.** A change that marks no boundary:

- a phrase's change of look on a track neither calm (`calm` at most `LookDirector.calmLooks`)
  nor cutting on phrases (`hardCut` at most 0.5): the free flock's turn and the change within a
  long section, over the panel's length;
- N in the window, where the director would mingle a phrase's change on this track; elsewhere
  N is its one-beat change;
- a calm track's drift, over the calm look's crossfade.

Section starts, drops, bursts, takeovers and their ends, contrast surges, a new track and hard
music's phrase cuts keep their quick changes; one of them during a mingle ends it, easing from
the blend. A running mingle holds off the next phrase's change and the drift for its length,
and no longer. With the panel's length at 0 nothing mingles, and a running mingle ends, its
rest easing over a beat as N's change does. Its length is in seconds, so a change of tempo or
an unlocked clock partway through neither stretches nor cuts it.

**The panel's values** are the owner's from the prototype, in a "Look Mingle" group after
"Look": length 8 bars, side change 2 bars (a particle changes side twice in it), loosening 0.4
at the middle (the formations' and shapes' pulls give that much at the blend's middle, easing
to none at the ends), switch time 0.12 of a side's cycle. They reach the director through
`LookMingle.Values`; the length is read once, when a mingle starts, and the other three each
frame. The director leaves them fixed in this slice (rule 7): the next slice drives them.

**The mingle is readable by value.** `Director.mingleState` gives the look it leaves, the look
it goes to, and its seconds so far and in all, for the panel's look line; it stays inside the
module until that line reads it.

**On the GPU**, six `float4` uniforms (`mingle`, `mingleFrom`, `mingleTo`, `formFrom`,
`formTo`, `mingleShapes`), and changes only in the steer kernel: `mingleSide`, `mingleOwn` and
`orbMingled` (new), `shapeSecond` (a branch, and the particle's identity), `shapeHold` (no
share for a free side's slot), `formationPull` (its weights as a parameter, its branches still
by the look's weights), and the steer function's body. The mingle's functions and
`formationPull` sit in `FlockFormationShaders` beside the shapes' pull; `orbMingled`, the orbs'
force with the side's attraction and spin, beside `orbAcceleration`. `mingleOwn` gives the
particle's side's scales, and each term of the sums takes its scale where the sum takes it:
the flow, each orb, the formations' and the shape's pulls, and the top speed. Only the twins
below scale them; the other kernels keep the expressions they had before the mingle.

**The mingle's code is a kernel variant.** A function constant, `steerMingle`, compiles every
mingle branch (the steer function's, `shapeSecond`'s and `shapeHold`'s) into a twin of each of
the seven steer kernels, and `FlockPipelines.steer(for:)` picks the twin only while a mingle
runs. A live branch that never ran still moved an M1 Pro's compiler's rounding of the rest by
up to 7e-5, against the 1e-6 `OrganicShapeTests.theKernelSwitchIsInvisibleInAFade` holds the
kernels to, and no one branch was to blame; compiled out, the kernels out of a mingle are the
ones from before it. The twins compile beside the others when the pipelines are made, so a
mingle's start waits on nothing: seven more pipelines, about 1.5 s more on a first launch
after a build on this Mac, cached by the system after. The director starts a mingle at its
share 0 and ends it at 1, where it changes nothing, so the switch is invisible, which
`FlockLookTests.theMingleKernelSwitchIsInvisible` holds to 1e-4 for the step in and the step
out (6e-8 here). In a mingle a particle pays `mingleSide` (a hash, a triangle wave and a
smoothstep) in `shapeSecond`, `shapeHold` and `mingleOwn`, three `mix`es and a few multiplies.
It used to add a second evaluation of the flow, the orbs and the formations' pull after the
sums; scaling the sums' own terms instead took the steer pass on mbp2021 from 3.77 to 3.55 ms
in a mingle between two shapes and from 2.18 to 1.97 between a shape and a free flock (1.90 with
no mingle), for the same forces to 6e-8 of a speed of 0.5. No new buffer, grid channel or pass.

## Consequences

- Neutral music's phrase changes now take 8 bars instead of one to two, and hold off the next
  phrase's change while they run, so a neutral track changes look somewhat less often.
- A calm track's drift mingles over its 30 s crossfade instead of the plain crossfade, a change
  to the first-run look of calm tracks.
- The free flock's time counts the old look's formation until the new one has half the flock
  (slice 2 counts the new one from the mingle's start).

## Slice 2: the director sets the mingle from the music

The owner, after the prototype: "the director should be able to control the length, side
change, loosen, switch time etc and dynamically change these like the rest of the parameters to
match the music and vibe."

**The rows.** Mingle length, side change, loosening and switch time are rows in
`ParameterOrchestrator.specs` (ADR 0267): the panel's value is the centre, the calm and hard
factors set the range a slow wanderer moves it in, and the table's ease and rate limit move it.
Their markers show on the panel rows through `Direction.value(of:)`. `Director.mingleValues`
reads them; with the panel's length at 0 it gives the panel's values, so a mingle stops at once
instead of waiting for the orchestrator to ease the length down. The length is read once, when
a mingle starts; the side change, loosening and switch time are read each frame and reach the
steer pass's uniforms in the same step.

**The ranges**, as factors of the panel's value, with the panel's defaults in brackets, at Drift Depth 1. A
track's calm and hardness blend the ranges, as for every row, so a track between the
characters lies between them.

| Value | Calm | Neutral | Hard | Build | Breakdown |
|---|---|---|---|---|---|
| Length (8 bars) | 2 to 4 (16 to 32 bars) | 0.85 to 1.2 (7 to 10) | 0.125 to 0.5 (1 to 4) | | +0.75 |
| Side change (2 bars) | 2 to 4 (4 to 8 bars) | 0.85 to 1.2 | 0.25 to 1 (0.5 to 2 bars) | -0.6 | |
| Loosening (0.4) | 0.5 to 1.2 (0.2 to 0.48) | 0.85 to 1.2 | 0 to 0.25 (0 to 0.1) | | |
| Switch time (0.12) | 1.5 to 2.5 (0.18 to 0.3) | 0.85 to 1.2 | 0.3 to 0.7 (0.04 to 0.08) | | |

A particle changes side twice in the side change, so hard music's 0.5 to 2 bars changes sides
on the beat to on the bar. A spec may now set its own floor for the factor, lifts and morph
included (`Spec.floor`, 0.2 as before for the other rows): the length's is 0.1 and the side
change's 0.25, so a hard mingle reaches a bar and its sides a beat through a build; the
loosening's is 0. The calm loosening reaches 1.2 of the panel's because a row's neutral range
is cut to the calm's and hard's together, and with a calm top under 1.2 neutral music's
loosening would not wander; it stays under neutral music's on average. The length's slider
stops at 32 bars, which cuts a calm breakdown's stretch short.

**The character sets these ranges in full, whatever the Drift Depth** (`Spec.fullCharacter`,
false for every other row, which behave as before: at depth 0 they sit at the panel's value,
which `LookMingleTests.theValuesRangesFollowTheCharacter` checks for cohesion). For the four
mingle rows the depth scales only the wander about the character's centre, the morph and the
lifts: at depth 0 a row sits at its character's centre, at 1 it wanders over the table's range.
Scaling the character's offset by the depth as well, as the other rows do, left a hard track's
mingle at 4 to 6 bars at the default depth of 0.6, which turns a cut into a long blend on music
that wants cuts. The panel's value is still the neutral centre and scales the whole range: a
panel length of 4 halves every character's lengths, and 0 still mingles nothing. At the
default depth of 0.6:

| Value | Calm | Neutral | Hard |
|---|---|---|---|
| Length | 19 to 29 bars | 7 to 9.4 bars | 1.2 to 3.8 bars |
| Side change | 4.7 to 7.3 bars | 1.7 to 2.4 bars | 0.7 to 1.8 bars |
| Loosening | 0.24 to 0.44 | 0.35 to 0.47 | 0 to 0.1 |
| Switch time | 0.20 to 0.28 | 0.105 to 0.14 | 0.04 to 0.08 |

A track between the characters blends the ranges: corpus track 03 (calm 0.87, hardness 0.28)
is not at the calm row's numbers.

**What mingles, by character.** A change that marks no boundary:

- on a calm or a neutral track (`hardCut` at most 0.5), every phrase's change: the free flock's
  turn and the change within a long section; a calm track's drift too, over the director's
  length in place of the panel's 30 s crossfade (`Director.drift`), which also spaces the
  drift. On a slow calm track the drifts are now at least a mingle's length plus the margin
  apart (up to about 138 s), which is intended, since the mingle is itself the motion;
- on a hard track (`hardCut` over 0.5), the change of every phrase whose index on the track's
  grid is odd (the deep map's phrases where its bars are sure, else the clock's count), so
  half of its phrase cuts become 1 to 4 bar mingles, and a seek or a replay gives the same
  answer as playing through. A hard mingle lasts a beat less than its phrase at most, so the
  next phrase's cut still comes. A
  mingle holds off the next phrase's change while it runs and starts none of its own, so a hard
  track changes look no more often than before: on the tests' hard map with every phrase's look
  past its hold, 4 changes in 70 s with the mingle and without, 2 of them mingled.

N mingles where every phrase's change does, calm and neutral tracks, and stays the one-beat
change on hard ones. Section starts (a recall among them), drops, bursts, takeovers, contrast
surges and a new track keep their quick changes, as in slice 1.

**The free flock's time counts a mingle's new formation from its start**, as for any other
change, where slice 1 counted the old one until the new one had half the flock. With calm
music's longer mingles, a drift into the cells look or a free look counted from its middle let
the director's chosen look stay a free or cells look for up to half a mingle past the band's
caps of 60 and 45 s (`FreeTimeTests` on ambient seeds 3, 8 and 9: 47.6 s of cells, 62 and
71 s of free looks). Counting from the start keeps the caps as the look's own, and a mingle
out of a look at its cap ends its stretch at once.

**A mingle respects the band's caps.** A mingle into the cells look or a free look is
shortened as it starts to its cap, 45 or 60 s, less a phrase, the time the band's change
needs; one into a shape keeps its length. As a backstop, a cap that falls due ends a running
mingle as a boundary does (`unmingle`), and the band's change follows.

**The look line** names a mingle as its own kind of change, with its seconds and the side
change at the last step: `mingle ■■■□□□□□□□ 5.10 of 13.70 s, sides every 2.0 bars, phrase cut`.

No shader change: the four values already reached the steer pass as uniforms.

## Deferred

- **Against mud in a long mingle** (slice 3), each kept only if stills earn it: sides that hold
  between downbeats and cross as a wave on a beat, bar or phrase; sides decided by place, a
  front that grows through the flock; shapes as ADR 0276's field forms while a mingle runs. If
  one works the loosening goes.
