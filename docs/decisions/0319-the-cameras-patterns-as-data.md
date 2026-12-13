# 0319. The camera's patterns as data

- **Date:** 2026-12-13
- **Status:** accepted

## Context

Phase 99, build-order item 15, 99v2c. Hard music's sequences had two patterns written as code in
`CameraCuts.applySequenceBeat` (nudge and flip, every four beats, ADR 0250), drawn 55 to 45. The
plan asks for a table of patterns the owner auditions with two keys, among them a build, a
backbeat and a riff row.

## Decision

**A pattern is a row of data.** `CameraPattern` gives each pattern a bar of steps, one a beat
(`lead`, `nudge`, `flip`, `jump`, `ease`, `rest`), and the share of sequences that draw it; the
cuts read the step on each beat the sequence counts, with a shape's views (each step lands on a
view, a nudge is a jump cut, ADR 0316) and without (the old turns). The two old patterns are
rows that reproduce their frames: `CameraCutsTests` pass unchanged. A pattern counts from the
bar line its sequence started on and makes no claim about which beat is the bar's first.

**One new row: jump and ease** (`[jump, rest, ease, rest]`): a jump on the bar's first beat and,
from its third, an eased move (the arrival, `ShotMove.Kind.arrival`) that lasts the two beats to
the next bar's jump, landing on a view while a shape shows. The draws: nudge and flip 0.55, every
four beats 0.3, jump and ease 0.15. A draw under 0.55 takes nudge and flip as before, so a track
draws the same sequences up to the third row's share.

## Not done, and what each waits on

- **Audition keys** `k` and `x`, and their marks file beside `visualizer-marks.tsv`: an AGENTS.md
  clause from the owner for the new file. Until then the table ships as drawn, not as kept.
- **The riff row:** 99v-b's `RiffDriver` reporting a confidence.
- **The backbeat row:** a sure downbeat's parity reaching the cuts (the map's downbeat on 9 of
  30 corpus tracks); with a snare-confirmed parity live, the owner's answer to question 3 of the
  research note.
- **The build row** (a push quickening with the riser, gaps halving 4, 2, 1, ½ beats, a hold,
  one far jump with the punch at the drop): an anchor to the drop's beat and the drop's
  exception to rule 8 in the cuts; ADR 0318's push is its first part.
- **Creep, stutter and snap, the fill:** creep needs a form over bars (bar index in the row);
  the stutter needs the stutter move wired on the clock's 8ths (the field of view or distance in
  steps); the fill needs the phrase's last bar counted. None needs the owner; they are the next
  rows to add.
- **Tempo folding** (a pattern's steps folded by powers of two when the clock counts double or
  half): every row today steps on whole beats at most once a beat, as the old two did.
