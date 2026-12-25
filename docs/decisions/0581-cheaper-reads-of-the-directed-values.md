# 0581. Cheaper reads of the directed values

- **Date:** 2026-12-24
- **Status:** accepted

## Context

A frame paced at 120 Hz took 2.1 ms of CPU on hard music at 2M particles in an optimized build on an
M1 Max, and over 3 ms one time in nine. The GPU can't start before most of that is done. A sample of the
frames' thread showed no one heavy function, but the same small waste everywhere:

- **Each read of a value left at its default made its whole `Spec` again.** For a choice that made all
  its options, with their labels.
- **Each lookup hashed the parameter's name.** The compiler hashes an enum with a raw value by it.
- **`DirectedTuning` held the direction, 4 KB,** which was copied wherever it was passed.
- **`LookGenes.init` checked every gene, by two sets, each frame** the evolving style eased.

## Decision

- **A parameter has a place** (`Tune.place`), the two bytes that tell the cases apart. The specs and their
  figures are made once, in arrays by place, and `hash(into:)` hashes it.
- **`TuningValues` is an array by place**, all the values, where it was a dictionary of those changed.
- **`DirectedTuning` holds a reference to the direction**, one allocation where it is made.
- `LookGenes.between` starts from one of its two looks, and `HalfSteer` drops old steps eight at a time.

The CPU time of a frame's thread, from making its buffer to committing its last pass, 4,560 frames
each way in alternating runs, mean / p95 in ms, and the frames over 3 ms:

| | before | after |
|---|---|---|
| hard | 2.14 / 3.42 / 522 | 1.42 / 2.70 / 93 |
| calm | 1.12 / 2.04 / 0 | 0.83 / 1.69 / 0 |
| zoom | 1.94 / 3.11 / 297 | 1.32 / 2.50 / 44 |

Of that the test's own music is 0.01 ms.

## Alternatives considered

- **A switch from case to number** — rejected: a second list of the parameters to keep in step. That
  the places have no gaps is checked when the tables are made.
- **The place worked out byte by byte**, for any count of cases — rejected: as fast optimized, but a
  third of the director's time in a debug build. As one cast it traps under 257 cases.
- **Every directed value worked out once a frame, in an array** — not built: about as many values as
  a frame reads.

## Consequences

What is left is spread thin: the director 0.5 ms, the rest of the uniforms 0.35, encoding 0.5.

Two kinds of late frame that `TurnsPerfTests` shows are the tests', not the app's. A frame that first
needs a kernel compiled waits for it, up to 264 ms when the system hasn't compiled it before. The app's frame goes on without (ADR 0569). And a thread of
default priority, as a test's is, now and then waits some 20 ms for a core; at the priority of the
app's, none did in 54,720 frames.
