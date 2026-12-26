import Choreography
import simd

extension FlockRenderer {
    /// How far from the line of sight through a note its glint reaches, in world units, and
    /// how hard it pushes the particles away from that line at its full light, in u/s²: a
    /// soft push, so the flock parts a little around it.
    static let noteReach: Float = 0.12
    static let notePush: Float = 0.9
    /// A glint's light at full strength, on the light a particle has: the steer pass makes
    /// a particle `1 + glint` times as bright.
    static let noteLight: Float = 24

    /// The way the camera looks, unit length: from the eye through the flock's center.
    static func lookWay(_ viewProjection: simd_float4x4) -> SIMD3<Float> {
        let unproject = viewProjection.inverse
        let near = unproject * SIMD4<Float>(0, 0, 0, 1)
        let far = unproject * SIMD4<Float>(0, 0, 1, 1)
        let way = SIMD3(far.x, far.y, far.z) / far.w - SIMD3(near.x, near.y, near.z) / near.w
        return simd_normalize(way)
    }

    /// The glints' places in the world: each on the plane through the flock's center that
    /// faces the camera, where the frame's `x` and `y` fall on it, so a key glints in the
    /// same place on the frame wherever the camera is, but for the aim, which shifts the
    /// whole picture and the glints with the body (`aimed`).
    static func notes(_ glints: SIMD16<Float>, viewProjection: simd_float4x4) -> (
        SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>
    ) {
        let center = viewProjection * SIMD4<Float>(0, 0, 0, 1)
        let depth = center.z / center.w
        let unproject = viewProjection.inverse
        func note(_ lane: Int) -> SIMD4<Float> {
            guard glints[4 * lane + 2] > 0 else { return .zero }
            let world = unproject * SIMD4(glints[4 * lane], glints[4 * lane + 1], depth, 1)
            return SIMD4(
                world.x / world.w, world.y / world.w, world.z / world.w,
                noteLight * glints[4 * lane + 2])
        }
        return (note(0), note(1), note(2), note(3))
    }

    /// The body radii off the body's middle that the frame's half width and half height stand for
    /// where a piano leads alone.
    static let leadRadii = SIMD2<Float>(1.9, 1.6)

    /// `notes` moved by `lead` (`NoteLead`) from their places on the frame to the same ones on a
    /// body of radius `reach` round `centre`, as the `camera` sees it: a body off the frame's middle
    /// or small on it was missed by most of its notes.
    static func onBody(
        _ notes: (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>), glints: SIMD16<Float>,
        lead: Float, centre: SIMD3<Float>, reach: Float, camera: FlockCamera
    ) -> (SIMD4<Float>, SIMD4<Float>, SIMD4<Float>, SIMD4<Float>) {
        guard lead > 0 else { return notes }
        func moved(_ note: SIMD4<Float>, _ lane: Int) -> SIMD4<Float> {
            guard note.w > 0 else { return note }
            let at = reach * leadRadii * SIMD2(glints[4 * lane], glints[4 * lane + 1])
            let place = SIMD4(centre + at.x * camera.right + at.y * camera.up, note.w)
            return note + (place - note) * lead
        }
        return (moved(notes.0, 0), moved(notes.1, 1), moved(notes.2, 2), moved(notes.3, 3))
    }
}
