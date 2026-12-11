import Foundation
import Testing

@testable import Analysis

/// The owner's marks (ADR 0274), on a temporary folder.
@Suite struct ListeningMarksTests {
    private func marks() throws -> ListeningMarks {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            "listening-marks-\(UUID().uuidString)", isDirectory: true)
        return ListeningMarks(
            file: folder.appendingPathComponent("marks", isDirectory: true)
                .appendingPathComponent("visualizer-marks.tsv", isDirectory: false))
    }

    @Test func marksReadBackInOrderWithTheirTracks() throws {
        let marks = try marks()
        #expect(try marks.read().isEmpty)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try marks.mark(seconds: 61.25, path: "/m/a.flac", artist: "A", title: "One", at: now)
        try marks.mark(seconds: 3.5, path: nil, artist: nil, title: "Two\tlines\nhere", at: now)
        let read = try marks.read()
        #expect(read.count == 2)
        #expect(
            read[0]
                == .init(seconds: 61.25, path: "/m/a.flac", artist: "A", title: "One", written: now)
        )
        #expect(read[1].path == nil && read[1].artist == nil)
        #expect(read[1].title == "Two lines here")
    }

    @Test func anUndoAppendsAndTakesBackOnlyTheLastMark() throws {
        let marks = try marks()
        try marks.mark(seconds: 10, path: "/m/a.flac", artist: nil, title: "One")
        try marks.mark(seconds: 20, path: "/m/a.flac", artist: nil, title: "One")
        let before = try String(contentsOf: marks.file, encoding: .utf8)
        #expect(try marks.undo().seconds == 20)
        let after = try String(contentsOf: marks.file, encoding: .utf8)
        // Nothing written is rewritten: the undo is a line added at the end.
        #expect(after.hasPrefix(before))
        #expect(after.split(separator: "\n").count == 4)
        #expect(try marks.read().map(\.seconds) == [10])
        try marks.mark(seconds: 30, path: "/m/a.flac", artist: nil, title: "One")
        #expect(try marks.read().map(\.seconds) == [10, 30])
        try marks.undo()
        try marks.undo()
        #expect(throws: ListeningMarks.Problem.nothingToUndo) { try marks.undo() }
        #expect(try marks.read().isEmpty)
    }

    /// Marks and unmarks asked for one after another, as keys are pressed, land in that order
    /// under one header, while others write from other threads at once.
    @Test func writesLandInTheOrderAskedUnderOneHeader() throws {
        let marks = try marks()
        let others = try self.marks()
        let done = DispatchGroup()
        // Mark 0 to 39; after every third mark, take it back.
        var expected: [Double] = []
        for index in 0..<40 {
            done.enter()
            marks.mark(seconds: Double(index), path: nil, artist: nil, title: "T") { result in
                #expect((try? result.get()) != nil)
                done.leave()
            }
            expected.append(Double(index))
            if index % 3 == 2 {
                done.enter()
                marks.undo { result in
                    #expect((try? result.get())?.seconds == Double(index))
                    done.leave()
                }
                expected.removeLast()
            }
        }
        DispatchQueue.concurrentPerform(iterations: 20) { index in
            try? others.mark(seconds: Double(index), path: nil, artist: nil, title: "O")
        }
        done.wait()
        #expect(try marks.read().map(\.seconds) == expected)
        #expect(try others.read().count == 20)
        for file in [marks.file, others.file] {
            let text = try String(contentsOf: file, encoding: .utf8)
            #expect(text.components(separatedBy: ListeningMarks.header).count == 2)
        }
    }

    /// A track with no title is marked, read back and taken back like any other.
    @Test func aMarkWithNoTitleReadsBack() throws {
        let marks = try marks()
        try marks.mark(seconds: 5, path: "/m/a.flac", artist: nil, title: "")
        try marks.mark(seconds: 6, path: "/m/a.flac", artist: nil, title: "")
        #expect(try marks.read().map(\.title) == ["", ""])
        #expect(try marks.undo().seconds == 6)
        #expect(try marks.read().map(\.seconds) == [5])
    }

    @Test func aFileThatIsntMarksFailsWithItsLine() throws {
        let marks = try marks()
        try marks.mark(seconds: 1, path: nil, artist: nil, title: "One")
        let handle = try FileHandle(forWritingTo: marks.file)
        handle.seekToEndOfFile()
        handle.write(Data("not a mark\n".utf8))
        try handle.close()
        #expect(throws: ListeningMarks.Problem.badLine(3, "not a mark")) { try marks.read() }
    }
}
