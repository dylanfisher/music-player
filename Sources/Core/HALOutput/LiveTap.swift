import Foundation
import Playback

/// `DeviceOutput`'s `PlayedAudio`: while on, each stream the control thread writes gets a
/// `TapRing` at its first write, and the reader hands over only what the device has played, by
/// the IO proc's count of bytes consumed less the device's latency (ADR 0254). Off, a write costs
/// one uncontended lock.
///
/// Unchecked Sendable: `lock` guards `mode`, `session` and `published`; `producer` belongs to
/// the control thread, and the reader's state below it to the one reader thread.
final class LiveTap: PlayedAudio, @unchecked Sendable {
    private enum Mode: Equatable { case off, mono, stereo }

    private let lock = NSLock()
    private var mode: Mode = .off
    /// Counts the times the tap turned on or changed mode, so a ring from an earlier session is
    /// never written again.
    private var session: UInt64 = 0
    /// The ring of the stream being written, for the reader.
    private var published: TapRing?

    private var producer: TapRing?

    private var reading: TapRing?
    private var staged = [Float](repeating: 0, count: TapDecimator.maxInputFrames + 1)
    private var stagedRight: [Float] = []
    private var stagedFrame: UInt64 = 0
    private var stagedCount = 0
    private var stagedNext = 0
    /// Whether a tapped sample of `reading` has played, which tells silence from nothing tapped.
    private var reached = false

    /// Whether a ring exists for the stream being written; the control thread's to ask.
    var hasRing: Bool { producer != nil || lock.withLock { published != nil } }

    func tap(_ on: Bool) {
        setMode(on ? .mono : .off)
    }

    func tapStereo(_ on: Bool) {
        setMode(on ? .stereo : .off)
    }

    private func setMode(_ next: Mode) {
        lock.withLock {
            guard next != mode else { return }
            mode = next
            published = nil
            if next != .off { session += 1 }
        }
    }

    // MARK: The control thread

    /// The ring to copy `owner`'s writes into while the tap is on, made by `make` the first
    /// time in a session; nil from `make` leaves the stream untapped.
    func ring(
        for owner: AnyObject, make: (_ session: UInt64, _ stereo: Bool) -> TapRing?
    ) -> TapRing? {
        let (mode, session) = lock.withLock { (self.mode, self.session) }
        guard mode != .off else {
            producer = nil
            return nil
        }
        if let producer, producer.session == session, producer.owner === owner { return producer }
        let made = make(session, mode == .stereo)
        producer = made
        lock.withLock {
            if self.mode != .off, self.session == session { published = made }
        }
        return made
    }

    /// The stream written to changed or went away: what was tapped of the last one is dropped.
    func streamChanged() {
        producer = nil
        lock.withLock { published = nil }
    }

    // MARK: The reader

    func readPlayed(into samples: UnsafeMutableBufferPointer<Float>) -> PlayedSamples? {
        readRuns(maxSamples: samples.count) { to, from, isStereo in
            for offset in 0..<from.count {
                let left = staged[from.lowerBound + offset]
                let right = isStereo ? stagedRight[from.lowerBound + offset] : left
                samples[to + offset] = left == right ? left : 0.5 * (left + right)
            }
        }
    }

    func readPlayedStereo(
        intoLeft left: UnsafeMutableBufferPointer<Float>,
        right: UnsafeMutableBufferPointer<Float>
    ) -> PlayedSamples? {
        readRuns(maxSamples: min(left.count, right.count)) { to, from, isStereo in
            _ = UnsafeMutableBufferPointer(rebasing: left[to...]).update(from: staged[from])
            _ = UnsafeMutableBufferPointer(rebasing: right[to...])
                .update(from: isStereo ? stagedRight[from] : staged[from])
        }
    }

    /// Hands `emit` what has played, a run of `staged` at a time: where it goes in the caller's
    /// buffers, where it lies in `staged`, and whether `stagedRight` holds the right channel. A run
    /// is copied, or skipped where the device never played it, in one go: a track that replaces
    /// another leaves seconds of samples to skip, 30 ms of a frame when looked at one by one.
    private func readRuns(
        maxSamples: Int, emit: (_ to: Int, _ from: Range<Int>, _ isStereo: Bool) -> Void
    ) -> PlayedSamples? {
        guard let ring = lock.withLock({ mode != .off ? published : nil }) else {
            adopt(nil)
            return nil
        }
        if ring !== reading { adopt(ring) }
        let played = Int64(ring.consumed() / UInt64(ring.bytesPerFrame)) - ring.latencyFrames
        let discards = ring.currentDiscards
        let step = UInt64(ring.factor)
        var count = 0
        while count < maxSamples {
            if stagedNext == stagedCount {
                let block: (frame: UInt64, count: Int)?
                if ring.isStereo {
                    if stagedRight.isEmpty {
                        stagedRight = [Float](repeating: 0, count: TapDecimator.maxInputFrames + 1)
                    }
                    block = staged.withUnsafeMutableBufferPointer { left in
                        stagedRight.withUnsafeMutableBufferPointer { right in
                            ring.readStereoBlock(
                                intoLeft: left.baseAddress!, right: right.baseAddress!)
                        }
                    }
                } else {
                    block = staged.withUnsafeMutableBufferPointer {
                        ring.readBlock(into: $0.baseAddress!)
                    }
                }
                guard let block else { break }
                (stagedFrame, stagedCount, stagedNext) = (block.frame, block.count, 0)
                continue
            }
            let frame = stagedFrame + UInt64(stagedNext) * step
            guard Int64(frame) < played else { break }
            /// The samples from `frame` on that lie before `end`, past it.
            func samples(before end: UInt64) -> Int { Int((end - frame + step - 1) / step) }
            var run = stagedCount - stagedNext
            if let skipped = discards.first(where: { $0.contains(frame) }) {
                stagedNext += min(run, samples(before: skipped.upperBound))
                continue
            }
            run = min(run, maxSamples - count, samples(before: UInt64(played)))
            for discard in discards where discard.lowerBound > frame {
                run = min(run, samples(before: discard.lowerBound))
            }
            reached = true
            emit(count, stagedNext..<stagedNext + run, ring.isStereo)
            stagedNext += run
            count += run
        }
        return reached ? PlayedSamples(count: count, sampleRateHz: ring.sampleRateHz) : nil
    }

    private func adopt(_ ring: TapRing?) {
        reading = ring
        stagedCount = 0
        stagedNext = 0
        reached = false
    }
}
