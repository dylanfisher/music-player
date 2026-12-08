# 0243. The live tap and analysis

- **Date:** 2026-12-07
- **Status:** accepted

## Context

Phase 99 adds a particle visualizer that moves with the music. It needs, once per display
frame (60 to 120 Hz), features of what the listener is hearing now: band energies, a level and
onsets. Playback decodes ahead into an 8-second ring buffer (ADR 0029) that the CoreAudio IO
proc reads; the IO proc is C only and must not allocate, lock or call Swift (AGENTS.md), and the
plan's Later note on a live visualizer asked for the copy to be on the producer side. Part 99a
builds the tap and the analysis; 99b and 99c draw them.

## Decision

**The tap is on the producer side.** `RenderStream.writeChunk` and `write(_:)`, the only two
places the control thread writes the device's ring, hand each write's device-format bytes and
the written byte they start at to a `TapRing` while a reader has turned the tap on. Copying in
the IO proc would put Swift, or a second ring write and a downmix, on the real-time thread; on
the producer it costs the control thread, which already decodes in bursts, a few percent more
work, and `HALRender` and the IO proc don't change. Off, a write costs one uncontended
`NSLock`: Swift atomics need macOS 15's Synchronization, and a write is a 32k-frame chunk, a
few a second.

**What's copied:** the mean of the channels as Float32, brought down by a whole factor,
`Int(rate / 44_100)`, so every common rate arrives at 44.1 or 48 kHz (768 kHz at 45.2 kHz),
through a Blackman-windowed sinc of 24 × factor + 1 taps (`vDSP_desamp`). It passes the bands
up to 16 kHz flat and rejects by about 70 dB whatever would fold below 16 kHz. Decimating at
the tap, rather than picking an FFT hop from the rate, keeps the analysis the same at every
rate and the tap's ring a quarter (192 kHz) to a sixteenth (705.6 kHz) of what it would be: it
holds the device ring's frames plus a second, 4 MB at 44.1 or 192 kHz, allocated per stream
while the tap is on. The samples are taken before the digital volume and the IO proc's fades,
so the picture doesn't change with the volume.

**What's never copied:** DoP, and any layout the IO proc copies opaque. Their streams get no
ring, and the reader returns nil, "nothing tapped", which the display tells from silence. A
network renderer has no tap either: `Output.playedAudio` is nil for `RendererOutput`.

**The delay to what has played.** The ring carries blocks, each headed by the written frame its
first sample sits at (the center of the frames its filter covers). The reader hands over a
sample only once that frame is before `HALRenderConsumedBytes` less the device's latency
(`DeviceFormat.latencySeconds`), so the features follow the sound, not the ring's fill. Samples
arrive in the IO proc's cycles, a few milliseconds each on a typical device.

**What's dropped.** Every `HALRenderDiscard` now goes through `RenderStream.discard`, which
tells the ring too; every discard ends where the producer is, so a new one covers any that
starts later, and the ring keeps at most 8 for the reader, which skips samples inside one. A
seek drops what was queued before it, and a replaced next track the queued one, neither ever
read; the few milliseconds of fade-out a seek plays from the old audio are dropped with it. A
new stream (a format change, a device change) or a stop drops the ring; the new stream gets one
at its first write. Turning the tap off drops it too, and turning it on again starts a new
session whose ring only the next write makes. A pause stops the consumed count, so the reader
returns 0 samples, which is silence, not nothing. A full ring drops the new block: the producer
never waits for the reader.

**A ring starts at the next write.** Turned on mid-track, the tap has nothing of the 4 to 8
seconds already queued, so the display shows nothing tapped until the first audio written after
it plays. Copying everything always would remove the wait at a cost while nobody looks;
decoding the queued span a second time would need a second decoder and converter per track.
The visualizer opening onto a few seconds of an unforced flock is the price.

**The analysis** (`LiveAnalyzer`, in `Analysis`): a 1024-point Hann FFT (`PowerSpectrum`, the
file analysis's FFT, now any size) every 256 samples, about every 5.5 ms. Sixteen bands evenly
spaced in log frequency from 30 Hz to 16 kHz sum their bins' power; a band under two bins wide,
the lowest five at 44.1 kHz, reads the DFT at its middle instead, which tells it from its
neighbors where the 43 Hz bins can't. Band power and the window's level go on a dB scale from
-70 dB to 0 dB (a full-scale sine) as 0 to 1, risen to with a 10 ms time constant and fallen
from with 300 ms. Onsets for low (30–213 Hz), mid (213 Hz–2.25 kHz) and high (2.25–16 kHz) come
from spectral flux, the sum of the group's band rises between hops, against a threshold of 1.5
times its mean over 0.5 s and at least 0.2; an onset sets the group's pulse to 1, which decays
with 150 ms, and the group waits 60 ms before the next. Every constant is in seconds, so the
same holds at 44.1 and 48 kHz. Buffers are made once; a frame allocates nothing.

**What the display calls** (`LiveAnalysis`): `isTapping` turns the output's tap on and off,
and `features(now:)` reads everything played since the last call and returns `LiveFeatures`
(the bands as `SIMD16<Float>`, the level, the onsets as `SIMD3<Float>`, and `isTapped`). When
nothing has played for 100 ms, as in a pause, it fills the time with silence, at most 0.5 s a
call, so the picture falls quiet rather than freezing. A call analyzes at most the newest 0.5 s
of what's waiting: after a longer stall (the main thread blocked, a paused window) the older
part is read and skipped, and the analyzer starts over as at any discontinuity, so a call does
bounded work. One analysis reads an output at a time.

## Consequences

- The bench row "playback: CPU while playing 24/192 FLAC with the live analysis on" measures
  the copy and a 120 Hz reader together, against the same row with the tap off.
- The tap's ring keeps the stream it taps alive until the reader moves on, which can free a
  stream's buffers on the reader's thread; the IO proc has stopped reading by then.
- Rejected: a tap in the IO proc (real-time rules), always copying (costs playback while
  nobody looks), and a per-rate FFT size or hop instead of decimating (a ring at the device's
  rate, up to 16 times larger).
