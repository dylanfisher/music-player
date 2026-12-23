import Foundation
import Testing

@testable import Choreography

/// The frame journal (ADR 0423): a ring of the last frames and events, a dump of the 3 s before
/// a frame longer than 3 of the screen's intervals, at most one each 5 s, and the file a
/// development build appends the dumps to. The clock is the times the tests pass.
@Suite struct FrameJournalTests {
    private static let nominal = 1.0 / 60

    private static let display = FrameDisplay(
        refresh: nominal, longest: nominal, granularity: nominal, isFullScreen: true)

    private static func frame(
        _ interval: Double, wait: Double = 0.0005, drawable: Int? = nil, look: Int = 0
    ) -> FrameJournal.Frame {
        FrameJournal.Frame(
            interval: interval,
            cpu: FrameJournal.CPU(
                analysis: 0.0001, director: 0.0004, encoding: 0.0015, rest: 0.0005),
            drawableWait: wait, gpu: 0.006, gpuOwn: 0.0045, inFlight: 2, drawable: drawable,
            thinning: 1, particles: 4_000_000, headroom: 3.2, look: look)
    }

    private static func text(_ entry: FrameJournal.Entry, end: Double) -> String {
        let stamped = FrameJournal.Stamped(time: end, entry: entry)
        return FrameJournal.text(
            FrameJournal.Dump(entries: [stamped], end: end), refresh: nominal)
    }

    /// Runs `seconds` of frames at the screen's interval from `start`, returning the dumps
    /// asked for and the time of the last frame.
    private static func steady(
        _ journal: inout FrameJournal, from start: Double, seconds: Double
    ) -> (dumps: Int, end: Double) {
        var now = start
        var dumps = 0
        while now < start + seconds {
            now += nominal
            if journal.record(frame(nominal), at: now, nominal: nominal) != nil { dumps += 1 }
        }
        return (dumps, now)
    }

    /// Fails if the ring grows past its capacity or loses its order.
    @Test func theRingKeepsTheLatestOldestFirst() {
        var journal = FrameJournal()
        for index in 0..<(FrameJournal.capacity + 100) {
            journal.record(.rebuild(particles: index), at: Double(index))
        }
        let entries = journal.entries(since: -.infinity)
        #expect(entries.count == FrameJournal.capacity)
        #expect(entries.first?.entry == .event(.rebuild(particles: 100)))
        #expect(entries.map(\.time) == entries.map(\.time).sorted())
    }

    /// A frame of 3 intervals or less asks for nothing; one longer asks for a dump, which comes
    /// `followSeconds` later. Fails if the trigger is at a single interval or never, or the dump
    /// doesn't wait.
    @Test func onlyAFrameLongerThanThreeIntervalsAsksForADump() throws {
        var journal = FrameJournal()
        let (dumps, end) = Self.steady(&journal, from: 10, seconds: 4)
        #expect(dumps == 0)
        let three = journal.record(
            Self.frame(3 * Self.nominal), at: end + 0.05, nominal: Self.nominal)
        #expect(three == nil && journal.takeWaiting() == nil)
        let longer = journal.record(Self.frame(0.2), at: end + 0.25, nominal: Self.nominal)
        #expect(longer == nil)
        let after = Self.steady(&journal, from: end + 0.25, seconds: 1)
        #expect(after.dumps == 1)
        // Frames that stop before then give what there is.
        _ = journal.record(Self.frame(0.2), at: end + 9, nominal: Self.nominal)
        #expect(journal.takeWaiting()?.end == end + 9)
    }

    /// A second long frame within 5 s of a dump asks for none; one after does. Fails if every
    /// long frame dumps, or the limit never lifts.
    @Test func dumpsComeAtMostOnceEachFiveSeconds() {
        var journal = FrameJournal()
        var (_, now) = Self.steady(&journal, from: 0, seconds: 4)
        var dumps: [Bool] = []
        for interval in [0.2, 4, 1.5] {
            now += interval
            _ = journal.record(Self.frame(interval), at: now, nominal: Self.nominal)
            dumps.append(journal.takeWaiting() != nil)
        }
        #expect(dumps == [true, false, true])
    }

    /// The dump holds the 3 s before the long frame, the events between the frames among them,
    /// and reads them by name. A frame with a long wait is itself the long line, and says when
    /// the screen showed it. Even stretches share a line, so a dump is a quarter of what it was.
    /// Fails if it reaches further back, drops an event, misnames one, or puts the interval on
    /// another frame's line.
    @Test func theDumpHoldsTheLastThreeSecondsAndNamesWhatHappened() throws {
        var journal = FrameJournal()
        journal.record(.look("cells/triad"), at: 1)
        var (_, now) = Self.steady(&journal, from: 1, seconds: 4)
        journal.record(.map(seconds: 0.085), at: now + 0.001)
        journal.record(.screen(restarted: true), at: now + 0.002)
        journal.record(.thinning(from: 1, to: 2), at: now + 0.003)
        for (index, wait) in [0.0005, 0.2966, 0.0005].enumerated() {
            let interval = wait + 0.0034
            now += interval
            _ = journal.record(
                Self.frame(interval, wait: wait, drawable: index, look: 4), at: now,
                nominal: Self.nominal)
        }
        let end = now - 0.0039
        journal.presented(0, at: end - 0.3 + 0.010)
        journal.presented(1, at: end + 0.012)
        journal.presented(2, at: 0)
        let waiting = journal.takeWaiting()
        let dump = try #require(waiting)
        #expect(abs(dump.end - end) < 1e-9)
        #expect(dump.entries.allSatisfy { dump.end - $0.time <= FrameJournal.dumpSeconds })
        #expect(dump.entries.count > 160 && dump.entries.count < 175)
        #expect(!dump.entries.contains { $0.entry == .event(.look("cells/triad")) })
        let text = FrameJournal.text(dump, refresh: Self.nominal)
        #expect(text.contains("map taken in 85.0 ms"))
        #expect(text.contains("screen changed, link restarted"))
        #expect(text.contains("thinning 1 to 2"))
        let lines = text.components(separatedBy: "\n")
        #expect(
            lines[lines.count - 2]
                == "  0.000 s frame 300.0 ms: cpu 2.5 (analysis 0.1, director 0.4, encoding 1.5, "
                + "rest 0.5), wait 296.6, inputs 0.0, idle 0.9; gpu 6.0, own 4.5, in flight 2; "
                + "shown at 312.0, the one before up 302.0")
        #expect(lines.last?.hasSuffix("skipped by the screen") == true)
        #expect(lines.count < 30, "\(lines.count) lines")
        #expect(text.contains("frames, mean/worst ms: 16.7/16.7, 0 late; cpu 2.5/2.5"))
    }

    /// The development build's file only grows: a second dump is appended after the first.
    /// Fails if a dump rewrites the file or isn't written.
    @Test func theLogFileIsAppendedTo() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "frame-log-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = FrameLog(file: folder.appendingPathComponent(FrameLog.fileName))
        let dump = FrameJournal.Dump(
            entries: [FrameJournal.Stamped(time: 9, entry: .event(.capture))], end: 10)
        let heading = FrameJournal.Heading(
            look: "look torus/mono", display: Self.display, switches: "drawable last on")
        for _ in 0..<2 {
            let failed: (any Error)? = await withCheckedContinuation { done in
                log.dump(dump, heading: heading) { done.resume(returning: $0) }
            }
            #expect(failed == nil)
        }
        let text = try String(contentsOf: try #require(log.file), encoding: .utf8)
        #expect(text.components(separatedBy: "a long frame at").count == 3)
        #expect(text.contains("Z, look torus/mono, 60 Hz, full screen, drawable last on:\n"))
        #expect(text.components(separatedBy: " -1.000 s capture").count == 3)
    }

    /// A count that reads nothing asks for a dump once, at its onset, not on each frame it goes
    /// on, and again after one that read something; never while paused or before a count; a
    /// number that isn't one counts as nothing. Fails if it asks each frame, never re-arms,
    /// or asks while paused.
    @Test func anEmptyCountAsksOnceAtItsOnset() {
        var watch = EmptyCountWatch()
        let reads: [(Float?, Bool)] = [
            (nil, true), (0.4, true), (0, true), (0, true), (.nan, true), (0, false), (0.3, true),
            (.nan, true),
        ]
        let asks = reads.map { watch.onset(occupancy: $0.0, playing: $0.1) }
        #expect(asks == [false, false, true, false, false, false, false, true])
    }

    /// Particles put back ask at the first frame that finds some, with how many, not on each
    /// frame that goes on finding them, and again after a frame without; a new flock's count
    /// starts over. Fails if every growth asks, or a restart reads as none.
    @Test func lostParticlesAskOnceAtTheirOnset() {
        var watch = LostWatch()
        let asks = [0, 0, 5, 9, 9, 10, 10, 3].map { watch.onset(total: $0) }
        #expect(asks == [nil, nil, 5, nil, nil, 1, nil, 3])
        #expect(Self.text(.event(.lost(particles: 5)), end: 1).contains("5 particles"))
    }

    /// The empty count's entry and a failed command buffer's are in the dump with their values,
    /// and share the 5 s limit with a long frame's. Fails if the values are left out or an
    /// entry dumps inside the limit.
    @Test func aLossNamesItsLanesAndWhatItCameAfter() {
        var journal = FrameJournal()
        journal.record(.rebuild(particles: 8), at: 1)
        journal.record(.look("torus/mono"), at: 8)
        journal.record(.seek, at: 9)
        journal.record(.paused(false), at: 9.5)
        let since = journal.since(10)
        #expect(
            since
                == "rebuild 9.0 s, thinning change never, new look 2.0 s, track change never, "
                + "seek 1.0 s, pause 0.5 s")
        func text(_ lanes: [String], _ occupancy: Float) -> String {
            let found = FrameJournal.LostStep(
                lost: 5, drawn: 8, kernel: "plain", occupancy: occupancy, lanes: lanes,
                since: since)
            return Self.text(.event(.lostStep(found)), end: 10)
        }
        #expect(
            text([], .nan).hasSuffix(
                "lost 5 of 8 drawn, kernel plain, occupancy not a number; since the last: "
                    + "\(since); every lane of the last steps was finite"))
        #expect(
            text(["kick.y nan", "kick.z inf"], 0.5).hasSuffix(
                "occupancy 0.5; since the last: \(since); not finite: kick.y nan; kick.z inf"))
    }

    @Test func anEmptyCountsEntryNamesWhatTheStepHad() throws {
        var journal = FrameJournal()
        let found = FrameJournal.EmptyCount(
            occupancy: 0, lit: 0, step: 0.0167, kernel: "fieldOnly with a mingle", mingle: 0.99,
            particles: 2_000_000, thinning: 4, screenChanges: 2)
        let first = journal.recordDumping(.emptyCount(found), at: 20)
        let dump = try #require(first)
        let text = FrameJournal.text(dump, refresh: Self.nominal)
        for word in [
            "occupancy 0", "fieldOnly with a mingle", "mingle 0.99", "thinning 4", "2 screen",
        ] {
            #expect(text.contains(word), "\(word) in \(text)")
        }
        let soon = journal.recordDumping(.commandFailed("lost"), at: 22)
        #expect(soon == nil)
        let after = journal.recordDumping(.commandFailed("lost"), at: 26)
        let later = try #require(after)
        #expect(
            FrameJournal.text(later, refresh: Self.nominal).contains(
                "a command buffer failed: lost"))
    }
}
