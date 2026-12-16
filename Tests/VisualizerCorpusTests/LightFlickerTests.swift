import Foundation
import Testing

@testable import VisualizerCorpus

/// The two flickers (ADR 0402) on generated frames at 60 a second: a blink of single cells, the
/// whole frame pulsing, a slow swell and a cell that turns on and stays.
struct LightFlickerTests {
    static let fps = 60.0
    static let frames = 180
    static let base: Float = 0.1

    /// `frames` grids, each cell's light `light(frame, cell)`.
    static func grids(_ light: (Int, Int) -> Float) -> [LightGrid] {
        (0..<frames).map { frame in
            LightGrid(
                luminance: (0..<LightGrid.cells).map { light(frame, $0) }, lit: 1, white: 0)
        }
    }

    /// On for 2 frames of every 6: ten times a second.
    static func blinking(_ frame: Int) -> Bool { frame % 6 < 2 }

    /// A tenth of the cells blinking ten times a second read about one blink a second a cell;
    /// the frame's light moves with them, so the frame figure reads too.
    /// Mutation: a blink counted only at the brightest frame of its quarter second reads 0,
    /// each blink no brighter than the one before.
    @Test func aBlinkingCellReadsHigh() {
        let grids = Self.grids { frame, cell in
            cell % 10 == 0 && Self.blinking(frame) ? 4 * Self.base : Self.base
        }
        let blinks = LightFlicker.cellBlinks(grids, framesPerSecond: Self.fps)
        #expect(abs(blinks - 1) < 0.15, "\(blinks)")
        #expect(LightFlicker.wholeFrame(grids.map(\.mean), framesPerSecond: Self.fps) > 1)
    }

    /// The whole frame doubling ten times a second reads high as the frame's flicker and near 0
    /// as the cells', whose whole-frame part is taken out.
    /// Mutation: dividing each cell by 1, not by its frame's gain, reads ten blinks a cell.
    @Test func aWholeFramePulseReadsInTheFrameNotTheCells() {
        let grids = Self.grids { frame, _ in Self.blinking(frame) ? 2 * Self.base : Self.base }
        let frame = LightFlicker.wholeFrame(grids.map(\.mean), framesPerSecond: Self.fps)
        #expect(frame > 10, "\(frame)")
        let blinks = LightFlicker.cellBlinks(grids, framesPerSecond: Self.fps)
        #expect(blinks < 0.05, "\(blinks)")
    }

    /// A swell of half the light over two seconds, of the whole frame and of a part of it, reads
    /// low in both.
    /// Mutation: the frame-to-frame change of the light itself, its slow mean not taken out,
    /// reads the swell at about 1.
    @Test func aSlowSwellReadsLow() {
        func swell(_ frame: Int) -> Float {
            Self.base * (1 + 0.5 * sin(Float.pi * Float(frame) / Float(Self.fps)))
        }
        let whole = Self.grids { frame, _ in swell(frame) }
        #expect(LightFlicker.wholeFrame(whole.map(\.mean), framesPerSecond: Self.fps) < 0.1)
        let part = Self.grids { frame, cell in cell % 3 == 0 ? swell(frame) : Self.base }
        #expect(LightFlicker.cellBlinks(part, framesPerSecond: Self.fps) == 0)
        #expect(LightFlicker.cellBlinks(whole, framesPerSecond: Self.fps) == 0)
    }

    /// A cell that turns on and stays on, as a lit shape arriving, brightest as it arrives, is
    /// no blink: it doesn't turn off again within a quarter second.
    /// Mutation: the rise over the least before it alone, not over both sides', reads a blink
    /// of each such cell.
    @Test func aCellThatTurnsOnAndStaysIsNoBlink() {
        let grids = Self.grids { frame, cell in
            guard cell % 10 == 0, frame >= 90 else { return Self.base }
            return frame == 90 ? 5 * Self.base : 4 * Self.base
        }
        #expect(LightFlicker.cellBlinks(grids, framesPerSecond: Self.fps) == 0)
    }

    /// A black run and one shorter than the slow window read 0, not a division by zero.
    @Test func aBlackOrShortRunReadsZero() {
        let black = Self.grids { _, _ in 0 }
        #expect(LightFlicker.wholeFrame(black.map(\.mean), framesPerSecond: Self.fps) == 0)
        #expect(LightFlicker.cellBlinks(black, framesPerSecond: Self.fps) == 0)
        let short = Array(Self.grids { frame, _ in Self.blinking(frame) ? 1 : 0 }.prefix(5))
        #expect(LightFlicker.cellBlinks(short, framesPerSecond: Self.fps) == 0)
    }
}
