import Foundation
import simd

@testable import Choreography
@testable import Visualizer
@testable import VisualizerCorpus

/// 99u's Time on shape in a run over a real track: each showing of a shape, its seconds to form
/// and seconds formed. A rendered run measures forming on the GPU, as the shape test does, and
/// how far off the shape its held particles sit; a run without the renderer goes by the
/// shape's weight.
extension FlockTrackTests {
    /// How often, in frames, a rendered run measures whether the shape has formed: twice a
    /// second. It waits for the GPU then, so a multiple of the frames it commits in, 30.
    static var formedEvery: Int { max(Int(fps / 2) / 30, 1) * 30 }
    /// Every how many held particles the measure reads.
    static let formedStride = 16

    /// The shape test's bound: a shape is formed once its held particles sit this near their
    /// places, over its radius.
    static let formedOff: Float = 0.15

    /// The mean distance of the particles the shape holds from their places, over its radius,
    /// with one shape up; nil with none or two.
    static func offShape(_ renderer: FlockRenderer) throws -> Float? {
        guard let step = renderer.lastStep, step.shapeWeights.x > 0, step.shapeWeights.y == 0,
            let kind = ShapeKind(rawValue: Int(step.shapeKinds.x + 0.5))
        else { return nil }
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
        return sum / Float(max(count, 1)) / step.shapeWeights.z
    }

    /// The summary's lines for the showings: each one's shape, start, seconds to form and
    /// formed, the median of `offShape` over it, its figure in the frame's median (ADR 0381),
    /// and whether it held the 8 beats that count, then the counted share.
    static func showingsSummary(
        _ recorder: TimelineRecorder, offShape: [(seconds: Double, off: Float)],
        figures: [(seconds: Double, figure: FigureInFrame)]
    ) -> String {
        var text = "showings of shapes (start, to form, formed, held):\n"
        for showing in recorder.showings {
            func within(_ seconds: Double) -> Bool {
                seconds >= showing.start && seconds < showing.end
            }
            let offs = offShape.filter { within($0.seconds) }.map(\.off).sorted()
            let off =
                offs.isEmpty || !showing.formation.isLibraryShape
                ? "" : String(format: ", off %.2f R", offs[offs.count / 2])
            let figure =
                FigureInFrame.median(of: figures.filter { within($0.seconds) }.map(\.figure)).map {
                    String(
                        format: ", figure inside %.2f span %.2f offset %@", $0.inside, $0.span,
                        $0.offset.map { String(format: "%.2f", $0) } ?? "behind")
                } ?? ""
            text += String(
                format: "  %@ at %@: to form %@, formed %.1f s, held %.1f s%@%@%@\n",
                showing.formation.rawValue, clock(Float(showing.start)),
                !showing.formation.isLibraryShape
                    ? "-" : showing.toForm.map { String(format: "%.1f s", $0) } ?? "never",
                showing.formed, showing.held, off, figure,
                showing.counted ? "" : " (under 8 beats)")
        }
        let counted = recorder.showings.filter(\.counted).count
        text += "showings counted: \(counted) of \(recorder.showings.count)\n"
        return text
    }
}
