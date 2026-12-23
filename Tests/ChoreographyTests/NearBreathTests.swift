import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// The breath from close in (`NearBreath`, ADR 0517), on generated calm music.
@Suite(.largeStack) struct NearBreathTests {
    static func frames(
        _ lever: Double, formation: Formation, genre: String = "Ambient",
        distance: Double = 1.5, seconds: Double = 40,
        source: @escaping (Double) -> LiveFeatures = DirectorTests.ambient
    ) -> [Direction] {
        var base = TuningValues()
        base[.nearBreath] = lever
        base[.cameraDistance] = distance
        base[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
        var director = Director(seed: 5)
        director.startTrack(
            VisualizedTrack(title: "Haze", artist: nil, genre: genre), seed: 5)
        return DirectorTests.run(
            seconds: seconds, base: base, director: director, source: source
        ).map(\.direction)
    }

    /// From close in, calm music's particles are let apart and drawn together again, both within
    /// a breath, by small steps, with the light and the camera the same to the bit. Fails if the
    /// breath isn't stepped, jumps, or reaches the light or the camera.
    @Test func closeInTheParticlesEaseApartAndTogether() {
        let on = Self.frames(1, formation: .vortex)
        let off = Self.frames(0, formation: .vortex)
        let settle = zip(on, off).map { $0.ambience.settle / $1.ambience.settle }
        let breath = settle.suffix(Int(NearBreath.freeSeconds * Float(DirectorTests.fps)))
        #expect(breath.min()! < 0.65 && breath.max()! > 1.35, "\(breath.min()!), \(breath.max()!)")
        let steps = zip(settle, settle.dropFirst()).map { abs($1 / $0 - 1) }
        #expect(steps.max()! < 0.01, "\(steps.max()!)")
        #expect(on.map(\.light) == off.map(\.light))
        #expect(on.map(\.camera) == off.map(\.camera))
        #expect(on.map(\.cameraDistance) == off.map(\.cameraDistance))
    }

    /// With the camera outside, or on hard music, the director is as at 0.
    @Test func fromOutsideOrOnHardMusicNothingChanges() {
        let outside = [1.0, 0].map {
            Self.frames($0, formation: .rings, distance: 4, seconds: 20)
        }
        let hard = [1.0, 0].map {
            Self.frames(
                $0, formation: .vortex, genre: "Techno", seconds: 20, source: DirectorTests.hard)
        }
        // Compared first, so a failure doesn't print every frame.
        let (sameOutside, sameHard) = (outside[0] == outside[1], hard[0] == hard[1])
        #expect(sameOutside)
        #expect(sameHard)
    }

    /// On a locked clock a breath takes whole bars, 8 s at least, and starts on a bar's first
    /// beat.
    @Test func aBreathTakesWholeBars() {
        var clock = BeatClock()
        var breath = NearBreath()
        let (beat, dt) = (0.5, Float(1.0 / 60))
        var starts: [Double] = []
        for frame in 0..<(80 * 60) {
            let before = breath.phase
            _ = clock.follow(beat: Double(frame) / 60 / beat, beatSeconds: Float(beat), dt: dt)
            breath.step(aim: 1, clock: clock, dt: dt)
            if breath.phase < before - 0.5 { starts.append(Double(frame) / 60 / beat) }
        }
        let late = starts.suffix(3)
        #expect(zip(late, late.dropFirst()).allSatisfy { abs($1 - $0 - 16) < 0.1 }, "\(starts)")
        #expect(late.allSatisfy { abs(($0 / 16).rounded() * 16 - $0) < 0.1 }, "\(starts)")
    }
}
