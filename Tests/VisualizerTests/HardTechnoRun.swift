import Foundation
import Metal
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography
@testable import Visualizer

/// The 150 s of hard techno at full intensity that `hardTechnoStaysTightWithoutCollapsing`
/// measures, played once under `configure`'s tuning, with what it samples kept for any test to
/// read.
struct HardTechnoRun {
    let made: FlockRenderer
    /// The body's occupancy after each 30 steps from 20 s on, as if no flock had left it.
    var samples: [Float] = []
    /// The seconds of each sample.
    var times: [Double] = []
    /// The whole flock's occupancy while no takeover is in the picture, the director's picks' too.
    var framed: [Float] = []
    /// The flock's order then, every 2 s, with no field form up and under one.
    var orders: [Float] = []
    var fieldOrders: [Float] = []

    /// The occupancy under which a sample counts as collapsed.
    static let collapsedBelow: Float = 0.05

    var collapsedShare: Float {
        Float(samples.filter { $0 < Self.collapsedBelow }.count) / Float(max(samples.count, 1))
    }

    /// The panel's formation held to the sphere, and the orbs to `count` in `arrangement`, which
    /// is how the director's own draw is reached from the panel.
    static func holdingSphere(
        orbs count: Int, in arrangement: OrbArrangement
    ) -> (FlockRenderer) -> Void {
        { made in
            made.tuning[.formation] = Formation.allCases.firstIndex(of: .sphere).map(Double.init)!
            made.tuning[.orbArrangement] =
                OrbArrangement.allCases.firstIndex(of: arrangement).map(Double.init)!
            made.tuning[.directorOrbs] = 0
            made.tuning[.orbCount] = Double(count)
        }
    }

    /// Plays the run, `seconds` long, and calls `watch` with the renderer and the second after
    /// each sample.
    static func play(
        seconds: Double = 150, configure: (FlockRenderer) -> Void,
        watch: (FlockRenderer, Double, Float) throws -> Void = { _, _, _ in }
    ) throws -> HardTechnoRun {
        let made = try FlockRenderer(
            device: FlockRenderer.systemDevice(), particleCount: 250_000)
        configure(made)
        var run = HardTechnoRun(made: made)
        var shaping = AudioShaping()
        let fps = 60.0
        // Past two sections of 64 beats at 138 BPM, so each mood is seen.
        // Each batch's Metal objects are freed in its own pool: kept to the end, the readbacks'
        // and command buffers' grew the test past 8 GB.
        for batch in 0..<Int(seconds * fps / 30) {
            try autoreleasepool {
                let commands = try #require(made.makeCommandBuffer())
                for step in 0..<30 {
                    let time = Double(batch * 30 + step) / fps
                    let features = shaping.features(
                        live: DirectorTests.hard(time), mode: .live,
                        smoothingSeconds: made.tuning[.audioSmoothing], dt: 1 / fps)
                    made.encodeStep(features: features, dt: Float(1 / fps), on: commands)
                }
                commands.commit()
                commands.waitUntilCompleted()
                let now = Double(batch * 30 + 30) / fps
                guard Double(batch * 30) / fps > 20 else { return }
                let (occupancy, body, _, _, _, _) = try made.readCounts()
                run.samples.append(body)
                run.times.append(now)
                try watch(made, now, occupancy)
                guard made.director.looks.shape.takeover == 0 else { return }
                run.framed.append(occupancy)
                // By the field's share the step eased the motion by: over half is under a
                // form, none is none, and a sample between is dropped.
                let share = try #require(made.lastStep).organicD.w
                if batch % 4 == 0 {
                    let polarisation = try SwarmRendererTests.polarisation(made)
                    if share > 0.5 {
                        run.fieldOrders.append(polarisation)
                    } else if share == 0 {
                        run.orders.append(polarisation)
                    }
                }
            }
        }
        return run
    }
}
