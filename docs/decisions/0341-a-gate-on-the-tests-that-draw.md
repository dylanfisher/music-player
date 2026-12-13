# 0341. A gate on the tests that draw

- **Date:** 2026-12-13
- **Status:** accepted
- **Amends:** [0288](0288-the-frames-stack.md) (what `.largeStack` does)

## Context

A full `VisualizerTests` run with the soak tests starts about 311 test bodies before the first
one finishes. `.largeStack` ([ADR 0288](0288-the-frames-stack.md)) runs each body on a thread of
its own, so a body that waits on the GPU doesn't hold one of Swift Testing's pool threads, and
the pool starts the next test at once. Each body makes its own `FlockRenderer`. On a 64 GB Mac
(GPU wired limit 60.13 GB) the GPU's "in use" memory went from 18 MB to 56 GB in 2 s and peaked
at 59.7 GB, 0.4 GB under the limit. With anything else holding a little GPU memory, command
buffers failed with `kIOGPUCommandBufferCallbackErrorOutOfMemory` and 10 to 40 unrelated tests
went red (three of the last eight soaks).

A renderer's buffers, measured on a 48 GB Mac with `MTLDevice.currentAllocatedSize` around
`FlockRenderer.init`: about 18 MB of textures whatever the count, and 236 to 292 bytes a
particle (the particle buffers, the sorter's copy of them, and the two line tiles). That is
20 MB at 8,192 particles, 88 MB at 300,000, 482 MB at 2,000,000 and 1.18 GB at 5,000,000. The
default flocks carry the peak by their number: 311 bodies at the fixed 18 MB or more come to
5.6 GB before any large flock is counted, and a large flock adds up to 1.2 GB on top.

## Decision

**`.largeStack` takes a place at a gate for each test case it runs.** `TestGate` in `TestSupport`
is a counting gate with sixteen places, granted in the order asked for. `LargeStackTrait` awaits a
place before it moves the test to its large-stack thread, and gives it back when the test ends,
by throwing or not. The wait is a suspended task, not a blocked thread. The suite's own scope
takes none. At most sixteen tests that draw frames are alive at once, so about sixteen renderers
are (a test that makes several holds one place), and each is released when its test returns, since none is kept in a static.

The gate counts tests, not bytes. A test doesn't say how big its flock is before it makes it,
the sites that make renderers number about a hundred, and a bytes gate would need each of them
to ask for its weight, or a hook in `FlockRenderer` that production code carries for the tests.
`.largeStack` is already on every suite that draws, so the gate needs no edit to a test. Sixteen
places hold at most sixteen of the largest flocks, 5M particles at 1.2 GB each, about 19 GB at the
most, under a third of the 60 GB limit, and in a run of mostly small flocks about 300 MB.

Sixteen, about the 18 cores, because a test that draws spends most of its time waiting on the
GPU ([ADR 0270](0270-soak-tests-and-gpu-test-lock.md)) but not all of it: eight places made the
run 65% slower (197 s against 119 s), and 32 cut the peak to 5.7 GB, little under the 7.5 GB
with no gate. The tests that only step a director take a place too and hold it for a few milliseconds.

## Measured

On a 48 GB Mac (GPU limit 40.2 GB), a full `VisualizerTests` run with soak tests, GPU "in use"
memory sampled about three times a second. This Mac's device tier is 2M particles, below the
64 GB Mac's, and its GPU was not near its limit without the gate, so the figures show the
bound, not the failure:

| | peak | over the quiet figure | share of the limit | run |
|---|---|---|---|---|
| no gate | 7.53 GB | 5.89 GB | 18.7% | 119 s |
| sixteen places | 4.83 GB | 3.19 GB | 12.0% | 121 s |

## Alternatives considered

- **The GPU lock.** It holds one test process across worktrees; the tests inside a process still
  run side by side, which is where the peak is.
- **A gate by bytes**, a test asking for its flock's size. More exact, and an edit to every site
  that makes a renderer or a hook in the renderer. Revisit if sixteen of the largest flocks at
  once ever come near the limit.
- **A smaller default flock for tests.** It changes what the tests check.
