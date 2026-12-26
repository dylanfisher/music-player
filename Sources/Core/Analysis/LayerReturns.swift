import Foundation

/// Layer returns: the drums or the bass coming back, or coming in, inside a part, read from
/// their layer's strength a second (`SoundLayers`) rather than the pooled low band and the
/// mixed intensity, which a full mix saturates (beside `BassReturns`, which reads those). On
/// Vapourspace "Gravitational Arch Of 10" the drums fall to a third at 287 s and come back
/// at 302 while the intensity dips 0.99 to 0.89; on "Vacuum Boogie" the bass climbs from 11
/// to 189 of 255 with the low band flat. Read when a plan is laid, from the stored layers,
/// so it needs no new analysis.
package enum LayerReturns {
    /// A step of a layer's strength.
    package struct Step: Equatable {
        /// Where the part comes back, inside its first second up by half the rise.
        package var seconds: Double
        /// How far it rose, 0 to 1, from the most of its low stretch.
        package var rise: Float
        /// Whether the part was nowhere as strong in the `reachSeconds` before its low
        /// stretch: it comes in rather than back.
        package var entry: Bool
    }

    /// The seconds the part holds low before it steps, and those the step comes within.
    package static let lowSeconds = 6
    static let withinSeconds = 2
    /// The least rise, about 80 of the layer's 255.
    package static let leastRise: Float = 0.3
    /// The seconds the part stays up by half the rise after a return, and after an entry,
    /// so a fill or a single hit isn't one.
    static let returnHeldSeconds = 4
    static let entryHeldSeconds = 10
    /// How far before the low stretch a return looks for the part as strong as after it.
    static let reachSeconds = 30

    /// The most a part is before it joins the others (about 20 of the layer's 255), the least
    /// it is once in, and the seconds it stays that.
    static let absent: Float = 0.08
    static let joined: Float = 0.1
    static let joinedHeldSeconds = 8

    /// Where the voice and the bass come in together, each from near nothing within
    /// `withinSeconds` of the other and staying: neither rises `leastRise` alone, as where
    /// "Windowlicker"'s hook comes in while the drums thin. Without a bass layer the pitched
    /// bass's stretches stand for the bass, at the least it could be in. A step's rise is the
    /// two parts' rises added.
    package static func together(in map: SongMap) -> [Step] {
        guard let voice = map.layers?.voice else { return [] }
        let pitched = map.deep?.bassPitch.map { course in
            (0..<voice.strength.count).map { second in
                course.present.contains {
                    $0.startSeconds <= Double(second) && Double(second) < $0.endSeconds
                } ? joined : 0
            }
        }
        guard let bass = map.layers?.bass.map(strengths) ?? pitched else { return [] }
        let other = entries(of: bass)
        var steps: [Step] = []
        for first in entries(of: strengths(voice)) {
            guard
                let second = other.first(where: {
                    abs($0.seconds - first.seconds) <= Double(withinSeconds)
                }),
                steps.last.map({ first.seconds - $0.seconds >= Double(joinedHeldSeconds) }) ?? true
            else { continue }
            steps.append(
                Step(
                    seconds: max(first.seconds, second.seconds), rise: first.rise + second.rise,
                    entry: true))
        }
        return steps
    }

    private static func strengths(_ layer: SoundLayers.Layer) -> [Float] {
        layer.strength.map { Float($0) / 255 }
    }

    /// Each time a part of `strength` a second comes in from near nothing and stays.
    private static func entries(of strength: [Float]) -> [Step] {
        guard strength.count >= lowSeconds + joinedHeldSeconds else { return [] }
        return (lowSeconds...(strength.count - joinedHeldSeconds)).compactMap { second in
            let low = strength[(second - lowSeconds)..<second]
            let up = strength[second..<(second + joinedHeldSeconds)]
            guard low.allSatisfy({ $0 < absent }), up.allSatisfy({ $0 >= joined }) else {
                return nil
            }
            let level = up.reduce(0, +) / Float(up.count)
            return Step(
                seconds: Double(second) + Double(1 - min(strength[second] / level, 1)),
                rise: level - low.reduce(0, +) / Float(low.count), entry: true)
        }
    }

    /// Each step of `layer`: the part held under the stretch's most for `lowSeconds`, then up
    /// `leastRise` over that within `withinSeconds` and held; an entry held longer. Two
    /// within a held stretch are one, the first.
    package static func steps(of layer: SoundLayers.Layer) -> [Step] {
        let strength = layer.strength.map { Float($0) / 255 }
        var steps: [Step] = []
        var second = lowSeconds
        while second + withinSeconds <= strength.count {
            defer { second += 1 }
            let low = strength[(second - lowSeconds)..<second].max() ?? 0
            guard let top = strength[second..<(second + withinSeconds)].max(),
                top - low >= leastRise
            else { continue }
            let rise = top - low
            let half = low + rise / 2
            let earliest = max(0, second - lowSeconds - reachSeconds)
            let entry = !strength[earliest..<(second - lowSeconds)].contains { $0 >= half }
            let held = entry ? entryHeldSeconds : returnHeldSeconds
            guard
                let up = (second..<(second + withinSeconds)).first(where: { strength[$0] >= half }),
                up + held <= strength.count,
                strength[up..<(up + held)].allSatisfy({ $0 >= half })
            else { continue }
            // A second's strength is the mean of its activity: one the part enters partway
            // through holds that share of the level after it.
            let share = (strength[up] - low) / rise
            steps.append(
                Step(seconds: Double(up) + Double(1 - min(share, 1)), rise: rise, entry: entry))
            second = up + held - 1
        }
        return steps
    }
}

extension SongMap {
    /// The map with each breakdown of `indices` read as a main part: parts come in where it
    /// starts (`LayerReturns.together(in:)`), so it is nothing to calm down in.
    package func heardAsMain(_ indices: [Int]) -> SongMap {
        var map = self
        for index in indices where map.sections[index].kind == .breakdown {
            map.sections[index].kind = .main
        }
        return map
    }
}
