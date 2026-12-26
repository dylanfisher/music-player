import Foundation
import Testing

@testable import Analysis
@testable import Fixtures

/// A track one grid fits has the map it had before beats were found over stretches (ADR 0529),
/// value for value.
@Suite struct SteadyMapTests {
    static func digest(_ data: Data) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in data { hash = (hash ^ UInt64(byte)) &* 0x0000_0100_0000_01b3 }
        return String(hash, radix: 16)
    }

    /// A house track with a lull and a drop, and drum and bass, whose tempo is twice its felt
    /// beat, as the store would hold them. The hash was the revision before's
    /// until snares were read by their whole rise (revision 18), and until the acid line was read
    /// by its travel and the hits and figures were kept (revision 21).
    @Test func aTrackWithAGridKeepsItsMap() throws {
        var house = SongAudio(seconds: 75)
        house.drums(
            bars: 0..<16, bpm: 128, kick: [0, 4, 8, 12], snare: [4, 12], hat: [2, 6, 10, 14])
        house.pad(from: 30, to: 45, gain: 0.2)
        house.drums(
            bars: 24..<40, bpm: 128, kick: [0, 4, 8, 12], snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14])
        house.tone(55, from: 45, to: 75, gain: 0.2)
        var breaks = SongAudio(seconds: 33)
        breaks.drums(
            bars: 0..<24, bpm: 174, kick: [0, 10], snare: [4, 12],
            hat: [0, 2, 4, 6, 8, 10, 12, 14])
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let maps = [house.map, breaks.map]
        #expect(maps.allSatisfy { $0.beats != nil && $0.beatSpans == nil })
        let hash = Self.digest(try maps.reduce(Data()) { try $0 + encoder.encode($1) })
        #expect(hash == "b0921e499baddcdc")
    }
}
