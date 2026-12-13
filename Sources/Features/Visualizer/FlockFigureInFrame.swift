import Choreography
import simd

extension FigureInFrame {
    /// The figure a step's uniforms draw, as seen in its frame (ADR 0331): a form framed as a
    /// field form, of the shape's radius where it stands off the flock's center; any other
    /// look, the flock's reach about its center.
    init(step u: FlockUniforms) {
        let framed = u.organicA.x > 0 && u.shapeWeights.x + u.shapeWeights.y > 0
        let radius = framed ? u.shapeWeights.z : u.reach.x
        let center = framed ? SIMD3(u.organicF.x, u.organicF.y, u.organicF.z) * radius : .zero
        self.init(center: center, radius: radius, viewProjection: u.viewProjection)
    }
}
