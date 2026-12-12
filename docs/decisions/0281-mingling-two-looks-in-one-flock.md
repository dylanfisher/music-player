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
`formTo`, `mingleShapes`), and changes only in the steer kernel: `mingleSide` and `orbMingle`
and `mingleChange` (new), `shapeSecond` (a branch, and the particle's identity), `shapeHold`
(no share for a free side's slot), `formationPull` (its weights as a parameter, which may be
below 0, its branches still by the look's weights), and the steer function's body. The
mingle's functions and `formationPull` sit in `FlockFormationShaders` beside the shapes' pull.
A mingle's forces are added as one change after the flock's sums, under one branch, and it
works out its own flow and give again (`flowPull`, `shapeGiving`, the helpers the sums call)
rather than reading the sums' terms.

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
out (6e-8 here). In a mingle a particle pays `mingleSide` twice (a hash, a triangle wave and a
smoothstep), three `mix`es, a second pass over the orbs (`orbMingle`: a length, an exponential
and a few multiplies an orb) and a second `formationPull`. No new buffer, grid channel or pass.

## Consequences

- Neutral music's phrase changes now take 8 bars instead of one to two, and hold off the next
  phrase's change while they run, so a neutral track changes look somewhat less often.
- A calm track's drift mingles over its 30 s crossfade instead of the plain crossfade, a change
  to the first-run look of calm tracks.
- The free flock's time counts the old look's formation until the new one has half the flock.

## Deferred

- **The director sets the values from the music** (slice 2): length, side change, loosening and
  switch time as rows in `ParameterOrchestrator.specs` (ADR 0267), the panel's value the
  centre: long and slow on calm music, about these values on neutral, short with sides changing
  on the beat or the bar on hard music, where a mingle may replace some phrase cuts; the side
  change quickening through a build and the length stretching in a breakdown.
- **Against mud in a long mingle** (slice 3), each kept only if stills earn it: sides that hold
  between downbeats and cross as a wave on a beat, bar or phrase; sides decided by place, a
  front that grows through the flock; shapes as ADR 0276's field forms while a mingle runs. If
  one works the loosening goes.
