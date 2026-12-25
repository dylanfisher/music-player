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

2026-12-21, round 9 (plan entry 4n): the drums went unseen on hard tracks. The part's
energy is its intensity, scaled between the track's quietest twentieth and its single loudest
3 s; a loud, compressed track spends most of its time near the bottom of that range (live
0.01 to 0.14 on Acid Schroeder, peakgabber and Plastikman), so the budget held every drum but
the kick at 0.3 and the kick's flash, as light on a hit, at 0.1. Three changes, all inside
the lever. While a drum sounds, the energy is at least 0.5 times the absolute loudness of
the map's frame there (`IntensityMix.absolute`; the live 3 s mix, which lingers 3 s into a
breakdown, only without a map) times the drums layer's share of its usual strength: a loud part
holds back about 0.4, between a quiet part and a drop, and a loud buildup without drums as
before. Where the drums layer is at its usual strength and 0.2 over the voice's and the
bass's (`PartReading.drumsLead`), the lead drum's own flash keeps its light (Easy's intro
kick); a breakdown on a map with no layers is as before. A drum coming in after 2 bars
without it takes the lead (Plastikman's claps), and a tom's or clap's throw in the snare's
place, which takes the toms' and claps' share through its lever, is no longer scaled again by
the snare's (a clap read 0.09 of itself). Unjudged on the owner's tracks.

2026-12-22, round 10 (plan entry 4r): a slow build had too much going on (Alphawave 0:46,
Breathe 2:05). The marker is what the budget holds back, so its 0.22 at an intensity of 0.55 was
a budget nearly open, not one near its floor; and it eased only answers to hits. `QuietBuild`
holds the rest until the track's first peak: with the map, the first 2 bars whose intensity
averages 0.65, while the live reading is low and the mix at least 0.1 to 0.2 under the most the
track reaches, so round 9's compressed tracks aren't held; with none, in calm music in the
track's first 2 to 3 minutes. At its whole the swimmers keep a quarter of their share, a rift
opens every 2 bars at 0.4 of its size, and no takeover, macro-event, cannon, hard form, split or
swimmer showing starts. It closes over about a bar, opens over 2 as the music does, and goes
within a beat at the peak. Until the peak the budget's energy is the live reading where that is
lower than the map's, and after it leans there where the map's is 0.25 to 0.45 higher. The
colour's movement is the lead voice's: on a generated melodic build the hue went 8.9 times round
the wheel in 100 s, the same with no phrase jumps, wander or turn, so the hold follows the final
hue over 6 s (rule 13's hue tests run at Answer Budget 0). The numbers are guesses. Escape strands and tracers aren't held.

2026-12-22, later: they are now, by the same hold. Strands (ADR 0490) are eased, never counted:
near a whole hold a look lets them escape 0.4 times as often, and at its whole through 0.3 times
the ways and 0.35 times as far, all opening as it does. No tracer showing (ADR 0500) starts near a
whole hold, and one that is in falls back over its own ease. With no map the first look is drawn
before the calm is known, so a swimmer showing that the hold then hid came back the moment it
opened; it, and a tracer showing, now wait for their next own draw. On the generated build, 12
seeds with the map and without, from 10 to 60 s, the farthest strand reached 1.5 body radii, as
the hold opened, against 5.3 with the budget at 0. The numbers are guesses, unjudged on the
owner's tracks.

2026-12-25: where the music is loud, hard and drummed in itself the floors are 0.45 and 0.2, and a
hit that stands out over those around it keeps most of its share for its own length, in a slow
build too (ADR 0592, which says what to lower first).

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
