import Choreography
import simd

/// What the last steps gave the shaders, kept on the CPU so that when particles are lost the
/// frame journal can name the lane that wasn't finite (ADR 0423): each step's uniforms, orbs,
/// shocks and comets, which every particle reads. Keeping them costs a copy a step; they are
/// read only when a loss is reported. A loss is counted a step after the one that made it, and
/// read a frame or two after that, so more than one step is kept.
struct LostSteps {
    static let kept = 8

    private struct Step {
        var uniforms: FlockUniforms
        var orbs: [Orb]
        var shocks: [Shock]
        var comets: [Comet]
    }

    private var steps: [Step] = []
    private var next = 0

    mutating func keep(_ renderer: FlockRenderer) {
        guard let uniforms = renderer.lastStep else { return }
        if steps.count < Self.kept {
            steps.append(
                Step(
                    uniforms: uniforms, orbs: renderer.orbs.orbs, shocks: renderer.shocks,
                    comets: renderer.comets))
        } else {
            // Into the storage it has, so a step allocates nothing.
            steps[next].uniforms = uniforms
            steps[next].orbs.replaceSubrange(0..., with: renderer.orbs.orbs)
            steps[next].shocks.replaceSubrange(0..., with: renderer.shocks)
            steps[next].comets.replaceSubrange(0..., with: renderer.comets)
        }
        next = (next + 1) % Self.kept
    }

    /// A line for each lane that wasn't finite in a kept step, by its field's name: its value
    /// at the newest such step, how many steps back that was, 1 the last, and its value at the
    /// newest step it was finite. Empty when every lane of every kept step was finite.
    func notFinite() -> [String] {
        // Newest first.
        let lanes = (0..<steps.count).map { back in
            let step = steps[(next + steps.count - 1 - back) % steps.count]
            var lanes: [(String, Float)] = []
            Self.walk(step.uniforms, "", &lanes)
            Self.walk(step.orbs, "orbBuffer", &lanes)
            Self.walk(step.shocks, "shockBuffer", &lanes)
            Self.walk(step.comets, "cometBuffer", &lanes)
            return lanes
        }
        var named = Set<String>()
        var lines: [String] = []
        for (back, step) in lanes.enumerated() {
            for (name, value) in step where !value.isFinite && named.insert(name).inserted {
                let finite = lanes.lazy.compactMap { older in
                    older.first { $0.0 == name && $0.1.isFinite }?.1
                }.first
                lines.append(
                    "\(name) \(value) \(back + 1) steps back, last finite "
                        + (finite.map { "\($0)" } ?? "not kept"))
            }
        }
        return lines
    }

    /// Every float in `value`, by the path of field names to it from `name`.
    private static func walk(_ value: Any, _ name: String, _ lanes: inout [(String, Float)]) {
        func lane(_ part: String) -> String { name.isEmpty ? part : "\(name).\(part)" }
        switch value {
        case let value as Float: lanes.append((name, value))
        case let value as SIMD2<Float>:
            lanes += [(lane("x"), value.x), (lane("y"), value.y)]
        case let value as SIMD3<Float>:
            lanes += [(lane("x"), value.x), (lane("y"), value.y), (lane("z"), value.z)]
        case let value as SIMD4<Float>:
            lanes += [
                (lane("x"), value.x), (lane("y"), value.y), (lane("z"), value.z),
                (lane("w"), value.w),
            ]
        case let value as simd_float4x4:
            for column in 0..<4 { walk(value[column], lane("\(column)"), &lanes) }
        default:
            for (index, child) in Mirror(reflecting: value).children.enumerated() {
                // A tuple's labels are ".0" and on, an array's children have none.
                let label = child.label.map { String($0.drop { $0 == "." }) } ?? "\(index)"
                walk(child.value, lane(label), &lanes)
            }
        }
    }
}
