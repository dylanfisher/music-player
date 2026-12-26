# 0598. Spoken word is one body with no drops

- **Date:** 2026-12-25
- **Status:** accepted; not yet seen live

## Context

The owner, on a talk ("Whose game is it?"): "right now it is doing big drastic drops constantly, when
really it should be a simpler, more cohesive, almost storytelling like figure or shape". And: "this is
an emergent behavior based on analysis of a track with all (or mostly) - or some parts as spoken word".

The map calls a talk's pauses breakdowns and the words after them mains and drops. In its seven
minutes the director made 37 bursts and 3 comets, and heard drums in the consonants. The stored labels
tell speech apart: over a few seconds `speech` less `singing` or `rapping` stood at 0.8 on two talks,
and under 0.35 on 24 music tracks but one, whose intro is a voice sample.

## Decision

**How far each second is speech alone** (`SpokenWord.course`): speech over singing and rapping, meaned
over 9 s, less by up to 0.6 where the labels hear music with it and to nothing where the map has drums
or a bass. It runs from 0 to 1, so a talk over music is in between and a spoken passage in a song
counts there. It is eased over 3 s, times the lever Spoken Word.

**By as much, what answers music falls away:** the levers of bursts, comets, slams, chains, throws,
breaks, notes and drum answers are scaled toward 0 for the frame; the plan's events shrink and those
too small are dropped; the pauses are filled in for the reader of surges; the map's traits give way to
calm, slow ones, for the cast too. A look holds 80 s.

**The flock draws into one body** (`SpokenBodyShaders`): a force in the steer takes each particle to a
depth of its own in a tall, soft body, so there is no skin and the look's own flow runs on inside it.
Words send slow swellings up it, which are lit, a phrase stretches and leans it, and a pause stands it
up, still, dimmer and a fifth tighter. After some pauses, about once a minute, it takes another height, girth and bow, over 9 s.
4% of the particles take no part. It shrinks to as little as half to fit the frame.

**The camera looks at the figure as the count sees it** (`CameraFigure`), not at the body it is drawn
to: a helix's flow carries particles up past the body's top, so the figure stood up to 0.44 of the half
frame too high and was cut off. It turns by as much as someone speaks, over 3.6 s, so no word moves it.

## Alternatives considered

- **A talk mode with a scene of its own**, rejected: the owner asks for behavior that emerges, and a
  song with a spoken bridge would never reach it.
- **Following the voice's pitch or its level directly**, rejected: that is a meter. The words move the
  surface, and the phrase the whole.
- **Fixing the map's sections instead**, rejected: every track would be analyzed again, and the energy
  does rise after a pause. What is wrong is answering it as music.
- **The live detector's confidence**, rejected: it hears a voice, not whether it speaks or sings.

## Consequences

Without a map, or with one from before the labels, a talk still plays as music. A cappella singing and
rapping are none of this. Every value on a track with no speech alone is as it was.
