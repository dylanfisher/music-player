# 0323. Measuring the voice detector against sung spans

- **Date:** 2026-12-13
- **Status:** accepted

## Context

99w2 asks for a tool only the owner runs, as the survey of ADR 0128 is run, over tracks the
owner picks with the sung spans marked by hand: the frames right, the precision, the recall
and the false alarms on passages with no voice, after a 0.8 s median, against a gate of false
alarms under 15% (what trained detectors reach, Lee, Choi and Nam 2018). The spans are the
owner's to mark, and none are marked yet.

## Decision

**A corpus mode, `vocal`.** `./scripts/visualizer-corpus vocal [id...]` reads
`vocal-spans.tsv` beside the corpus copies, read only: a line a span, the track's id, its start
and end in seconds, tab-separated; a line with the id alone marks a track with no voice
anywhere. A track listed is voiced inside its spans and not outside them. For each listed
track it reads the detector's confidence a frame from the cached features (the stereo feed of
ADR 0320, so the centre mask is in), takes a median over 0.8 s, reads a voice at 0.5 or over,
and writes the figures, each track's and all together, with the gate's verdict, to
`.build/visualizer-corpus/vocal.md`. A missing table or a malformed line fails the run.

**The false alarms need no marks.** A track with no voice is a line with its id alone, so the
gate's figure can be read on the corpus's instrumentals (07 and 31 Beethoven, 15 Miles, 19
Parker, the false alarms the research expects) before the owner marks a sung span. The
precision and the recall wait on the marks.

## Consequences

- Test: `VocalMeasureTests.theFiguresCountTheFramesAgainstTheSpans`, a generated timeline with
  known spans; fails with the median left out.
- The run is the orchestrator's or the owner's (it reads every listed track's features, which
  are made again where the analysis changed): first with the instrumentals only, then with the
  owner's spans. Its figure decides whether the voice figure (ADR 0321) may run on the detector
  alone on a track with no stored names.
