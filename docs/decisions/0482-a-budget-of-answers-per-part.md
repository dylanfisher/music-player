# 0482. A budget of answers per part

- **Date:** 2026-12-20
- **Status:** accepted

## Context

Round 7 (plan item 99, entry 4), every new lever at 1, which the owner wants to keep: "this
scene should be a little bit more focused". Every answer fired at once, all the time and over
the whole body. At Wormhole 0:37, a lone kick in a buildup, the flash was at 0.80, the hit
light 3.9 and Kick Throw and Lone Kick 1.99; at Skream 0:25 the kick read 0.007 and the flash
was at 0.91 and full size. Two causes. Nothing weighed the answers against the part: each
answer's own lever and the track's character sized it. And the flash (ADR 0460) started at
size 1 on any kick wave, however small the kick that threw it, and its level is the directed
lever, which follows the calm and hardness, not the hit.

## Decision

`AnswerBudget` gives each answer a share, 0 to 1, each frame, from the part's energy as
`PartReading` reads it (ADR 0458). Over `PartReading.drivenRange` (0.3 to 0.65) the budget
opens: in a drop or an intense main part every share is 1; in a buildup or a quiet part one
lead keeps 1 and the rest ease toward 0.3, the light on a hit (the flash's level and size, the
hit light, the hats' sparkle) toward 0.1, and a held-back flash under 0.1 isn't started.
The lead is what the part's music has (rule 12): the kick while kicks sound, else the snare,
else the toms and claps, else the analysis's answer most wanting now (crash, swell, acid,
pulse, moment, turn, entrance). A driver counts as sounding for 2 bars after it last
answered; a lead whose driver falls silent holds until another sounds, so a lull's kick leads
the beat coming back, and the lead is chosen again at a section's start. The restraint eases
over 1.5 s; each share toward its target over a beat (at least 0.5 s), rising in a quarter
of that so a returning lead hits within its beat.

Answers already decided in the frame take their share at the end of `stepAnswers`: the kick's
wave and size (its throw, push and thump are those times their rows, so the rows aren't
scaled again), the snare's throw, the light and the bound's outline; the analysis's
answers and the toms take it through their lever, last frame's share. Answer Budget, 0 to 1,
default 1 (the owner's standing ask for new levers), scales the restraint; its panel marker is
the restraint now. At 0 every share is exactly 1 and the director is as before, bit for bit
(`atPartShareZeroTheDirectorIsAsBefore` runs at 0).

The flash's size is now the director's kick for the hit, given way as the wave is
(`KickWave.size` at strength 1), so a kick of 0.007 starts a flash of 0.007 at any budget. That
is a fix at the source, outside the lever: with Flash Travel at 0, the default before this
batch, it changes nothing.

2026-12-20: a burst (a drums return, the first kicks after a break) gives the kick the lead
and its whole share at once, so the kick that follows isn't held back at the beat's return
(`theBeatComingBackLiftsThePictureWithinABeat`: the kick rose 0.27 under its share of 0.3 to 1).

## Alternatives considered

- **Lower defaults** — rejected: the owner wants every lever at 1; the cure is the director's.
- **A fixed count of answers per part** — rejected: answers aren't discrete events of one
  size; a share eases, a count would switch answers on and off.
- **Scaling the levers in the panel's values** — rejected: `TuningValues` snaps each value to
  its row's step, so the shares would move in steps.
- **Scaling the directed Kick Throw and Hit White rows** — rejected: the throw already follows
  the wave's size, and a white row near its top moved faster than the orchestrator's 0.5
  spans a second as the budget eased.

## Consequences

The four named moments are unjudged (the owner's tracks aren't read by builders); the energy
of a buildup on a track with no drums layer is its section's intensity alone. Space, rhythm and
the arc aren't budgeted: they lean the body slowly and don't answer a hit. A moment's largest
hit is scaled with the rest where its part is quiet. The answers' own tests (Moment, Pulse
and Turn Answer) run at Answer Budget 0, as the budget would hold them back in their quiet
parts.
