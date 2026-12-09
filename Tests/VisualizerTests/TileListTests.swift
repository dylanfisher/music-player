import Metal
import Testing
import simd

@testable import Analysis
@testable import Visualizer

/// The lines drawn in tiles, when their lists are too short for a frame (ADR 0251).
@Suite(.serialized) struct TileListTests {
    static let width = 1280
    static let height = 720

    /// `frames` loud frames of a 20,000-particle flock in a 1280 by 720 target, the tile list
    /// given room for `entries` first when asked; the last frame's lit pixels in the top and
    /// the bottom thirds, and the renderer.
    static func lit(frames: Int, entries: Int? = nil, renderer given: FlockRenderer? = nil) throws
        -> (top: Int, bottom: Int, renderer: FlockRenderer)
    {
        let renderer =
            try given
            ?? FlockRenderer(
                device: FlockRenderer.systemDevice(), particleCount: 20_000)
        if let entries { try renderer.limitTileList(entries: entries) }
        renderer.tuning[.director] = 0
        renderer.tuning[.trails] = 0
        let target = try renderer.makeTarget(width: width, height: height)
        let commands = try #require(renderer.makeCommandBuffer())
        for _ in 0..<frames {
            renderer.encodeFrame(
                into: target, features: FlockRendererTests.loud, dt: 1.0 / 60, headroom: 1,
                on: commands)
        }
        commands.commit()
        commands.waitUntilCompleted()
        let pixels = try renderer.pixels(of: target)
        func count(rows: Range<Int>) -> Int {
            rows.reduce(0) { total, row in
                total
                    + (0..<width).filter {
                        let at = 4 * (row * width + $0)
                        return pixels[at] + pixels[at + 1] + pixels[at + 2] > 0
                    }.count
            }
        }
        return (count(rows: 0..<240), count(rows: 480..<height), renderer)
    }

    /// A frame whose entries are more than the list holds thins evenly: the bottom rows,
    /// past where a row-major cut would fall, still light, and the list grows to hold the
    /// next frame.
    @Test func anOverFullFrameThinsEvenlyAndTheListGrows() throws {
        let full = try Self.lit(frames: 20)
        let thin = try Self.lit(frames: 20, entries: 5_000)
        #expect(thin.bottom > 0, "\(thin.bottom) lit at the bottom")
        #expect(
            Double(thin.bottom) > 0.5 * Double(thin.top) * Double(full.bottom)
                / Double(max(full.top, 1)),
            "top \(thin.top), bottom \(thin.bottom) against \(full.top), \(full.bottom)")
        #expect(thin.renderer.tileListEntries == 5_000)
        let grown = try Self.lit(frames: 2, renderer: thin.renderer)
        #expect(grown.renderer.tileListEntries > 5_000)
        #expect(grown.bottom > 2 * thin.bottom, "\(grown.bottom) after \(thin.bottom)")
    }

    /// A list that can't be grown draws the lines as lines and says so.
    @Test func aListThatCantGrowFallsBackToLines() throws {
        let renderer = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 20_000)
        renderer.tileListFailsToGrow = true
        _ = try Self.lit(frames: 20, entries: 5_000, renderer: renderer)
        let after = try Self.lit(frames: 2, renderer: renderer)
        #expect(renderer.tileNote != nil)
        #expect(after.top > 0 && after.bottom > 0)
    }
}
