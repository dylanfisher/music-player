import Foundation

/// What the director did, for the tuning panel (ADR 0247): the last `capacity` lines, each with
/// the time into the track and the beat. A ring, so a line costs the same however many came
/// before; lines come with events, not frames, so writing one allocates only its text.
package struct DirectorLog: Equatable {
    package static let capacity = 300

    private var ring: [String] = []
    private var next = 0
    /// Lines written since the start, which tells the panel whether to show them again.
    package private(set) var written = 0

    /// A newline in `text`, which a track's tags can hold, becomes a space: the panel trims
    /// its view by counting lines.
    package mutating func add(_ text: String, seconds: Float, beat: Int) {
        let minutes = Int(seconds / 60)
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        let line = String(
            format: "%d:%04.1f  beat %d  %@", minutes, seconds - Float(minutes * 60), beat, flat)
        if ring.count < Self.capacity {
            ring.append(line)
        } else {
            ring[next] = line
        }
        next = (next + 1) % Self.capacity
        written += 1
    }

    /// The lines written after the first `count` were, if the ring still holds all of them,
    /// else nil.
    package func lines(after count: Int) -> [String]? {
        let added = written - count
        guard added >= 0, added <= ring.count else { return nil }
        return Array(lines.suffix(added))
    }

    /// The lines kept, oldest first.
    package var lines: [String] {
        guard ring.count == Self.capacity else { return ring }
        return Array(ring[next...] + ring[..<next])
    }
}
