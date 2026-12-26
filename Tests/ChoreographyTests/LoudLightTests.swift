import Foundation
import Testing

@testable import Choreography

/// Loud music never stays dark (ADR 0621).
struct LoudLightTests {
    static let dt: Float = 1.0 / 60

    /// The stops after `seconds` of music at `level` in a part of 0.8, the drawn light `light` times
    /// what the stops raise it by.
    static func stops(
        light: Float, level: Float = 0.9, rests: Bool = false, lever: Float = 1.5,
        seconds: Float = 6
    ) -> LoudLight {
        var loud = LoudLight()
        for _ in 0..<Int(seconds / dt) {
            loud.seen = light * exp2(loud.stops)
            loud.step(level: level, energy: 0.8, rests: rests, lever: lever, dt: dt)
        }
        return loud
    }

    /// A dark picture in a loud part comes up and stays up; a bright one, a quiet part, a rest
    /// before a drop and the lever at 0 are left as they are, and so is a hit's short darkness.
    @Test func aLoudPartsDarkPictureComesUp() {
        #expect(Self.stops(light: 0.004).stops == LoudLight.most)
        let settled = Self.stops(light: 0.01).stops
        #expect(settled > 0.5 && settled < 1.5, "\(settled)")
        #expect(Self.stops(light: 0.05).stops == 0)
        #expect(Self.stops(light: 0.004, level: 0.3).stops == 0)
        #expect(Self.stops(light: 0.004, rests: true).stops == 0)
        #expect(Self.stops(light: 0.004, lever: 0).stops == 0)
        #expect(Self.stops(light: 0.004, seconds: 0.5).stops == 0)
    }

    /// It settles: the light that shows comes back late, and the stops don't pump, nor where a
    /// tracer showing gives the body's light back by them.
    @Test(arguments: [0, 0.35, 0.6] as [Float]) func itDoesntPump(dim: Float) {
        for light: Float in [0.002, 0.005, 0.008, 0.012] {
            var loud = LoudLight()
            var shown: [Float] = []
            var stops: [Float] = []
            for index in 0..<900 {
                loud.seen = index < 12 ? light * (1 - dim) : shown[index - 12]
                loud.step(level: 0.9, energy: 0.8, rests: false, lever: 1.5, dt: Self.dt)
                stops.append(loud.stops)
                shown.append(
                    light * exp2(loud.stops) * (1 - dim * (1 - loud.stops / LoudLight.most)))
            }
            let settled = stops[300...]
            #expect(settled.max()! - settled.min()! < 0.1, "\(light): \(settled.max()!)")
        }
    }

    /// It gives way within a second once there is light to spare or the music rests.
    @Test func itLetsGo() {
        for rests in [false, true] {
            var loud = Self.stops(light: 0.004)
            loud.seen = rests ? 0.012 : 0.1
            for _ in 0..<60 {
                loud.step(level: 0.9, energy: 0.8, rests: rests, lever: 1.5, dt: Self.dt)
            }
            #expect(loud.stops == 0, "\(loud.stops)")
        }
    }

    /// Where a loud part has stayed dark, a tracer showing gives the body its light back, and its
    /// lines keep theirs (they are not lifted for a dim that is gone).
    @Test func aTracerShowingGivesTheBodyItsLightBack() throws {
        var showing = TracerShowing()
        var change = 0
        while !showing.active.drawn {
            change += 1
            try #require(change < 100)
            for _ in 0..<240 {
                showing.step(changes: change, seed: 3, pace: 1, lever: 1, beat: 0.5, dt: Self.dt)
            }
        }
        var body: [Float] = []
        var lines: [Float] = []
        for given: Float in [0, 0.5, 1] {
            var direction = Direction(base: TuningValues())
            direction.tracers = 0.007
            showing.apply(to: &direction, givenBack: given)
            body.append(direction.light)
            lines.append(direction.tracerShowing.light * direction.light)
        }
        #expect(body[0] < body[1] && body[1] < body[2] && body[2] == 1, "\(body)")
        #expect(abs(lines[0] - lines[2]) < 1e-3, "\(lines)")
    }
}
