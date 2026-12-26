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

    /// It settles: the light that shows comes back `lag` late, and the stops don't pump.
    @Test func itDoesntPump() {
        for light: Float in [0.002, 0.005, 0.008, 0.012] {
            var loud = LoudLight()
            var stops: [Float] = []
            for index in 0..<900 {
                loud.seen = light * exp2(index < 12 ? 0 : stops[index - 12])
                loud.step(level: 0.9, energy: 0.8, rests: false, lever: 1.5, dt: Self.dt)
                stops.append(loud.stops)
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
}
