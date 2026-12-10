import Foundation
import simd

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// 99u's Time on shape in a run over a real track: each showing of a shape, its seconds to form
/// and seconds formed. A rendered run measures forming on the GPU, as the shape test does; a
/// run without the renderer goes by the shape's weight.
extension FlockTrackTests {
    /// How often, in frames, a rendered run measures whether the shape has formed.
    static let formedEvery = 30
    /// Every how many held particles the measure reads.
    static let formedStride = 16

    /// Whether the particles the shape holds sit within the shape test's 0.15 R of their
    /// places, with one shape up; false with none or two.
    static func formed(_ renderer: FlockRenderer) throws -> Bool {
        guard let step = renderer.lastStep, step.shapeWeights.x > 0, step.shapeWeights.y == 0,
            let kind = ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5))
        else { return false }
        let (a, b, c) = ShapeLegibilityTests.frame(step)
        let held = FlockShapeTests.held(try renderer.readPositions(), step)
        var sum: Float = 0
        var count = 0
        for id in Swift.stride(from: 0, to: held.count, by: formedStride) {
            let p = held[id]
            let point = SIMD3(p.x, p.y, p.z)
            let local = SIMD3(simd_dot(point, a), simd_dot(point, b), simd_dot(point, c))
            let wanted = FlockShapeTests.target(
                kind, variant: step.shapeKinds.y, id: UInt32(id), local: local,
                r: step.shapeWeights.z, params: step.shapeParams, spacing: step.fold.w)
            sum += simd_length(local - wanted)
            count += 1
        }
        return sum / Float(max(count, 1)) < 0.15 * step.shapeWeights.z
    }

    /// The summary's lines for the showings: each one's shape, start, seconds to form and
    /// formed, and whether it held the 8 beats that count, then the counted share.
    static func showingsSummary(_ recorder: TimelineRecorder) -> String {
        var text = "showings of shapes (start, to form, formed, held):\n"
        for showing in recorder.showings {
            text += String(
                format: "  %@ at %@: to form %@, formed %.1f s, held %.1f s%@\n",
                showing.formation.rawValue, clock(Float(showing.start)),
                showing.formation.shapeKind == .none
                    ? "-" : showing.toForm.map { String(format: "%.1f s", $0) } ?? "never",
                showing.formed, showing.held, showing.counted ? "" : " (under 8 beats)")
        }
        let counted = recorder.showings.filter(\.counted).count
        text += "showings counted: \(counted) of \(recorder.showings.count)\n"
        return text
    }
}
