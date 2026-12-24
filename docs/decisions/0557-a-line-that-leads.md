# 0557. A line that leads

- **Date:** 2026-12-23
- **Status:** accepted, unseen live

## Context

The owner, on the lead guitar of Roger Fisher's "Standing, Looking Up" at 0:24: "a standout set of
notes, kind of a "Vocal Phrasing" with the guiar, the director should understand and pick that up.
its kind of like an acid tb303 bass line". Only the hue and the form's place followed the melody
there: no reading says that one line leads (plan 4ag).

## Decision

**The reading**, `DeepMap.lead`, is a `Course` (ADR 0496) made by `LeadLine` from the melody readings
the map's pass makes already. The melody's confidence and its share of the salience can't say it:
on generated audio a strummed band with no lead gives notes as far over the rest as a guitar does.
What differs is how it is played. Each second keeps how much of the time the line sounds, how much
of that is held or bent, how often it jumps far, and the rests. A second's value is what those
say over the 3 s each side: bends count for most, held notes for some, rests between phrases add,
wild jumps take away. Present from 0.15, held 4 s. Every stored map is made again once.

On generated audio its mean is 0.90 for a guitar over a band, 0.36 with the guitar four times
quieter, 0.94 for a sung line, 0 for the band alone and 0.03 for a pad. **No real track was
measured**: the maps at hand hold no melody. Cost: 0.05 ms and 60 bytes a minute of audio.

**The answer**, `LeadPart`, under Lead Line. Where the line leads, the body itself reaches out on one
side (`LeadPartShaders`, a pass after the steer, forces only). No particle is given a place: what is
there is pushed outward from well inside the body, harder further out, in uneven strands, each its
own length, thickness and lateness, with gaps. Only the push along a strand and its sweep are set, so
the body's texture runs on into it. The pitch bends it, a slide more than its size, in about half a
second; a held note draws it out; in a rest it lets go and what is past the body is hurried home, in
about a second. The seed draws its side, base, length, width and strength, and a rest may draw again.
It starts from the particles' own middle, which the occupancy count reads, and takes the side of the
frame they leave empty. **With no map there is none**: a few live seconds can't tell a phrase that
leads from a band's top notes.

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
- **A limb of its own particles, each with a place along it** — rejected: it read as one smooth
  feather stuck on the body, and stayed out in the rests.
- **Strands moved further** — rejected: only looks with strands show it, and hardly (ADR 0554).

## Consequences

- A line with no bends, as a piano's, reads about half as strong or less, and fast steps not at all.
- On strips with a stand-in course a bright body's edge frays and bends; a sparse lattice's, less.
- The constants are guesses until a real map holds the course.
