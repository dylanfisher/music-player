import Foundation
import Testing

@testable import Choreography

/// The frame journal (ADR 0423): a ring of the last frames and events, a dump of the last 3 s
/// after a frame longer than 3 of the screen's intervals, at most one each 5 s, and the file a
/// development build appends the dumps to. The clock is the times the tests pass.
@Suite struct FrameJournalTests {
    private static let nominal = 1.0 / 60

    private static func frame(_ interval: Double, look: Int = 0) -> FrameJournal.Frame {
        FrameJournal.Frame(
            interval: interval, cpu: 0.003, drawableWait: 0.0005, gpu: 0.006, gpuOwn: 0.0045,
            inFlight: 2, thinning: 1, particles: 4_000_000, headroom: 3.2, look: look)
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

    /// A frame of 3 intervals or less asks for nothing; one longer asks for a dump. Fails if
    /// the trigger is at a single interval or never.
    @Test func onlyAFrameLongerThanThreeIntervalsAsksForADump() {
        var journal = FrameJournal()
        let (dumps, end) = Self.steady(&journal, from: 10, seconds: 4)
        #expect(dumps == 0)
        let three = journal.record(
            Self.frame(3 * Self.nominal), at: end + 0.05, nominal: Self.nominal)
        #expect(three == nil)
        let longer = journal.record(Self.frame(0.2), at: end + 0.25, nominal: Self.nominal)
        #expect(longer != nil)
    }

    /// A second long frame within 5 s of a dump asks for none; one after does. Fails if every
    /// long frame dumps, or the limit never lifts.
    @Test func dumpsComeAtMostOnceEachFiveSeconds() {
        var journal = FrameJournal()
        var (_, now) = Self.steady(&journal, from: 0, seconds: 4)
        var dumps: [Bool] = []
        for interval in [0.2, 4, 1.5] {
            now += interval
            let dump = journal.record(Self.frame(interval), at: now, nominal: Self.nominal)
            dumps.append(dump != nil)
        }
        #expect(dumps == [true, false, true])
    }

    /// The dump holds the last 3 s, the events between the frames among them, and reads them
    /// by name. Fails if it reaches further back, drops an event, or misnames one.
    @Test func theDumpHoldsTheLastThreeSecondsAndNamesWhatHappened() throws {
        var journal = FrameJournal()
        journal.record(.look("cells/triad"), at: 1)
        var (_, now) = Self.steady(&journal, from: 1, seconds: 4)
        journal.record(.map(seconds: 0.085), at: now + 0.001)
        journal.record(.screen(restarted: true), at: now + 0.002)
        journal.record(.thinning(from: 1, to: 2), at: now + 0.003)
        now += 0.3
        let recorded = journal.record(Self.frame(0.3, look: 4), at: now, nominal: Self.nominal)
        let dump = try #require(recorded)
        #expect(dump.allSatisfy { now - $0.time <= FrameJournal.dumpSeconds })
        // 2.7 s of frames before the long one, the three events and the long frame.
        #expect(dump.count > 160 && dump.count < 170)
        #expect(!dump.contains { $0.entry == .event(.look("cells/triad")) })
        let text = FrameJournal.text(dump, end: now)
        #expect(text.contains("map taken in 85.0 ms"))
        #expect(text.contains("screen changed, link restarted"))
        #expect(text.contains("thinning 1 to 2"))
        #expect(
            text.hasSuffix(
                "  0.000 s frame 300.0 ms, own cpu 2.5, wait 0.5, gpu 6.0, own gpu 4.5, "
                    + "in flight 2, thinning 1, 4000000 particles, headroom 3.20, look 4"))
    }

    /// The development build's file only grows: a second dump is appended after the first.
    /// Fails if a dump rewrites the file or isn't written.
    @Test func theLogFileIsAppendedTo() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "frame-log-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let log = FrameLog(file: folder.appendingPathComponent(FrameLog.fileName))
        let entries = [FrameJournal.Stamped(time: 9, entry: .event(.capture))]
        for _ in 0..<2 {
            let failed: (any Error)? = await withCheckedContinuation { done in
                log.dump(entries, end: 10) { done.resume(returning: $0) }
            }
            #expect(failed == nil)
        }
        let text = try String(contentsOf: try #require(log.file), encoding: .utf8)
        #expect(text.components(separatedBy: "a long frame at").count == 3)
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
        let dump = [FrameJournal.Stamped(time: 1, entry: .event(.lost(particles: 5)))]
        #expect(FrameJournal.text(dump, end: 1).contains("5 particles"))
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
            return FrameJournal.text(
                [FrameJournal.Stamped(time: 10, entry: .event(.lostStep(found)))], end: 10)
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
        let text = FrameJournal.text(dump, end: 20)
        for word in [
            "occupancy 0", "fieldOnly with a mingle", "mingle 0.99", "thinning 4", "2 screen",
        ] {
            #expect(text.contains(word), "\(word) in \(text)")
        }
        let soon = journal.recordDumping(.commandFailed("lost"), at: 22)
        #expect(soon == nil)
        let after = journal.recordDumping(.commandFailed("lost"), at: 26)
        let later = try #require(after)
        #expect(FrameJournal.text(later, end: 26).contains("a command buffer failed: lost"))
    }
}
