import Choreography

/// The camera of one frame as a corpus run records it: the distance the look and the framing
/// asked for, the floored one the frame is drawn from, the field of view, the floor's eased
/// reach and how much of the nearer framing the counted fog took back, and the burst's scatter.
/// A render reads them from its renderer. A timeline run has no GPU: it steps a rig of its own
/// with no floor, so its floored distance is the framed one times the build's push, and its
/// reach, held back and scatter are unknown.
struct CameraReading: Equatable {
    var framed: Float
    var floored: Float
    var fieldOfView: Float
    var reach: Float?
    var heldBack: Float?
    var scatter: Float?

    static let header = "framed\tfloored\tfov\treach\theld\tscatter"

    init(
        framed: Float, floored: Float, fieldOfView: Float, reach: Float? = nil,
        heldBack: Float? = nil, scatter: Float? = nil
    ) {
        (self.framed, self.floored, self.fieldOfView) = (framed, floored, fieldOfView)
        (self.reach, self.heldBack, self.scatter) = (reach, heldBack, scatter)
    }

    /// `pose`'s distances and field of view, with `floor`'s reach and held back and the
    /// burst's `scatter` when the run has them.
    init(_ pose: CameraRig.Pose, floor: CameraFloor? = nil, scatter: Float? = nil) {
        self.init(
            framed: pose.framedDistance, floored: pose.floored, fieldOfView: pose.fieldOfView,
            reach: floor?.reach, heldBack: floor?.heldBack, scatter: scatter)
    }

    /// The values tab-separated in `header`'s order, `-` for one not known.
    var columns: String {
        func value(_ number: Float?) -> String {
            number.map { String(format: "%.3f", $0) } ?? "-"
        }
        return [framed, floored, fieldOfView, reach, heldBack, scatter].map(value)
            .joined(separator: "\t")
    }

    /// The columns of no reading, for a run that records none.
    static let none = Array(repeating: "-", count: 6).joined(separator: "\t")
}
