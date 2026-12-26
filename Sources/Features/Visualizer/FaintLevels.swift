import Choreography
import Metal
import simd

/// Levels too low to see, taken as 0 for a step (ADR 0625). An effect that fades by an exponential
/// never reaches 0, and the kernels leave its code out only at 0: in a fifth to two thirds of a
/// song's frames a build's pull, the flock's parts, the stereo image, the species or the mingling
/// round the body ran in whole at a strength down to 1e-31. Each lane here is one whose effect
/// grows from nothing with it, so dropping it changes a place, a speed or a light by less than a
/// thousandth of what the effect gives in full. What fades keeps its own state, so nothing starts
/// or ends at another time.
enum FaintLevels {
    /// Of what is a weight or a share of 1, and of an acceleration by the distance, per second².
    static let weight: Float = 1e-3
    /// Of a light, as a share of the particle's own, and of a turn of its hue, in radians.
    static let light: Float = 3e-3
    /// Of how far a hit leans to its side, as a share of the hit.
    static let lean: Float = 0.01
    /// Of how far a kick's wave moves what it passes, in world units.
    static let moved: Float = 1e-4

    /// Whether a kick's wave neither moves nor lights what it passes enough to see.
    static func isFaint(wave: Shock) -> Bool {
        abs(wave.shape.x) < moved && wave.shape.z < weight
    }
}

extension FlockUniforms {
    /// Takes the levels too low to see as 0. Before the first pass of a step that reads them.
    mutating func dropFaint() {
        func drop(_ level: inout Float, under least: Float) {
            if abs(level) < least { level = 0 }
        }
        drop(&species.x, under: FaintLevels.weight)
        drop(&orbit.x, under: FaintLevels.weight)
        drop(&localOrder.x, under: FaintLevels.weight)
        drop(&fold.x, under: FaintLevels.weight)
        drop(&parts.0.w, under: FaintLevels.weight)
        drop(&pulse.z, under: FaintLevels.weight)
        // The build's pull and its turn go together: the steer reads both by the first.
        if max(abs(pulse.x), abs(pulse.y)) < FaintLevels.weight { (pulse.x, pulse.y) = (0, 0) }
        drop(&stereoSide.w, under: FaintLevels.light)
        drop(&stereoLight.x, under: FaintLevels.light)
        drop(&stereoLight.y, under: FaintLevels.light)
        // With no hat or snare there is no hit to lean.
        drop(&stereoLight.z, under: hat.x == 0 && hat.z <= 0 ? .infinity : FaintLevels.lean)
        drop(
            &stereoLight.w,
            under: snare.x == 0 && snare.y == 0 && snare.z <= 0 ? .infinity : FaintLevels.lean)
    }
}

extension [Shock] {
    /// Those the steer pass's shells take, first, then empty slots: the kernels stop at the first
    /// of those (`shockPush`). A kick's wave is in `kickWaves` instead.
    var shellsFirst: [Shock] {
        let shells = filter { $0.shape.z > 0 && $0.shape.w <= 0 }
        return shells + [Shock](repeating: .none, count: count - shells.count)
    }
}

extension [Comet] {
    /// Those in flight or whose swirl is left, first, then empty slots, up to all the kernels
    /// read, who stop at the first of those (`cometPush`).
    var flyingFirst: [Comet] {
        let flying = filter { $0.shape.y > 0 || $0.swirl.x > 0 }
        return flying + [Comet](repeating: .none, count: FlockEvents.cometCount - flying.count)
    }
}

extension MTLComputeCommandEncoder {
    /// Binds `values`, 4 KB at most.
    func setLanes<Value>(_ values: [Value], index: Int) {
        values.withUnsafeBytes { setBytes($0.baseAddress!, length: $0.count, index: index) }
    }
}
