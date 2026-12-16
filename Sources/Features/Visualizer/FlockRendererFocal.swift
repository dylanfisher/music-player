import Choreography
import Foundation

/// The focal shell's band (ADR 0417), drawn on the body the occupancy count measures.
extension FlockRenderer {
    /// The seconds the body's surfaces ease over, so the band doesn't step with each count,
    /// about twice a second.
    static let focalBodySeconds: Float = 0.3

    /// The uniform for `frame` on the body the last count measured, whose centre is `centre`
    /// from the eye; zero for none, or before the first count.
    func focalBand(_ frame: FocalShell.Frame, centre: Float, dt: Float) -> SIMD4<Float> {
        guard frame.strength > 0, let bins = occupancyCount.depthBins,
            let measured = FocalShell.body(of: bins)
        else { return .zero }
        let share = 1 - exp(-max(dt, 0) / Self.focalBodySeconds)
        let body = focalBody.map { $0 + (measured - $0) * share } ?? measured
        focalBody = body
        return FocalShell.band(frame, body: body, bins: bins, centre: centre)
    }
}
