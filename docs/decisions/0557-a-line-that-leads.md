# 0557. A line that leads

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner, on the lead guitar of Roger Fisher's "Standing, Looking Up" at 0:24: "a standout set of
notes, kind of a "Vocal Phrasing" with the guiar, the director should understand and pick that up.
its kind of like an acid tb303 bass line". The hue and the form's place
followed the melody there and nothing else did: no reading says that one line leads (plan 4ag).

## Decision

**The reading**, `DeepMap.lead`, is a `Course` (ADR 0496) made by `LeadLine` from the melody readings
the map's pass makes already. The melody's confidence and its share of the salience can't say it:
on generated audio a strummed band with no lead gives notes as far over the rest as a guitar does.
What differs is how it is played. Each second keeps how much of the time the line sounds, how much
of that is held or bent, how often it jumps far, and the rests. A second's value is what those
say over the 3 s each side: bends count for most, held notes for some, rests between phrases add,
wild jumps take away. Present from 0.15, held 4 s. The revision is 17: every stored map is made again
once.

On generated audio its mean is 0.90 for a guitar over a band, 0.36 with the guitar four times
quieter, 0.94 for a sung line, 0 for the band alone and 0.03 for a pad. **No real track was
measured**: the maps at hand hold no melody but its register. Cost: about 0.05 ms a minute of audio
over the pass, and a byte a second of map.

**The answer**, `LeadPart`, under Lead Line. Where the line leads, 8 to 16% of the particles are
driven toward places of their own along a loose limb of 3 to 10 strands out of the body
(`LeadPartShaders`, a pass after the steer, forces only). The live pitch lifts it, a slide more than
its size, and runs out along it in half a second; a held note draws it out; in a rest it lets go. The
seed draws its side, root, length, thickness and strength, and a rest may draw again. When it starts,
it takes the side of the frame the body leaves empty. At 2,000,000 particles on the M1 Max a step
costs 0.23 ms more on the mean and 0.2 at p95. **With no map there is none**: a few
live seconds can't tell a phrase that leads from a band's top notes.

**One owner a channel** (rule 12), each by as much as the line leads: the budget (ADR 0482) holds the
others back by up to half and may give the line a loud part's lead; the note no longer moves the
form's aim, its lean, the melody's path or the strands (ADR 0554). It gives way to the voice's
figure, so a sung lead isn't doubled, to calm, builds and takeovers, and to drums that lead, but
those the less the surer the line: their lead is over the voice and the bass alone, and at 0:24 it
reads 0.9.

## Alternatives considered

- **The melody's confidence over seconds** — rejected: the band alone read 0.43 sure.
- **The voice's figure for any line** — rejected: a ball at the pitch's height has no length for a
  held note, and it swells by syllables no guitar has.
- **The melody's path, made longer** — rejected: it follows whoever leads the place, a riff or a
  piano too, and its 4% can't be seen.
- **Strands moved further** — rejected: only looks with strands show it, and hardly (ADR 0554).
- **Reading it live with no map** — rejected, as above.

## Consequences

- A line with no bends, as a piano's, reads about half as strong or less, and fast steps not at all.
- On strips with a stand-in course it reads on a sparse body, is faint beside a bright one and is
  lost in a body that fills the frame.
- The constants are guesses until a real map holds the course.
