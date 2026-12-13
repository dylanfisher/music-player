import simd

/// A shot (99v2b, ADR 0315): what the camera looks at, from how far, and from which way about
/// the formation's axis, so "side-on, a little above, close" means the same for every shape.
/// While a shape shows, a shot's way is one of the shape's views (`Formation.views`, rule 16).
/// Two shots in a row differ by `leastTurn` or by a size, unless a jump cut is asked for.
struct CameraShot: Equatable {
    /// What the shot looks at. The focus figure and the lead orb join when 99u2's figure
    /// reaches the camera.
    enum Subject: Equatable {
        case formation
    }

    /// How far the camera stands, as a multiple of the look's distance: the whole flock small
    /// in the dark, the whole flock, close, and inside it, which only a move that asks for it
    /// takes (the floor keeps the camera out of a fog of flock otherwise).
    enum Size: CaseIterable {
        case far, full, close, inside

        var distance: Float {
            switch self {
            case .far: 1.6
            case .full: 1
            case .close: 0.7
            case .inside: 0.4
            }
        }
    }

    var subject = Subject.formation
    var size = Size.full
    /// How far off the formation's axis the camera looks from, and how far around it from the
    /// axis's reference side (`back(axis:)`), in radians.
    var offAxis: Float
    var around: Float
    /// The view's own distance (`ShapeView.distance`), times the size's.
    var viewDistance: Float = 1

    var distance: Float { size.distance * viewDistance }

    /// Film's 30-degree rule: a cut that turns less at the same size reads as a glitch.
    static let leastTurn: Float = .pi / 6
    /// The sizes a cut picks among; `inside` is asked for by name.
    static let cutSizes: [Size] = [.far, .full, .close]
    /// Off the axis a shot without a shape's views stays this far from either pole.
    static let freeOffAxis: ClosedRange<Float> = 0.35...(Float.pi - 0.35)
    /// A jump cut's turn around the axis, under `leastTurn`.
    static let jumpCutTurn: ClosedRange<Float> = 0.15...0.35

    /// The unit way from the subject to the eye, about `axis`.
    func back(axis: SIMD3<Float>) -> SIMD3<Float> {
        let unit = FlockSpace.formationAxis(axis)
        let other: SIMD3<Float> = abs(unit.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        let side = simd_normalize(simd_cross(unit, other))
        let third = simd_cross(unit, side)
        return cos(offAxis) * unit + sin(offAxis) * (cos(around) * side + sin(around) * third)
    }

    /// The angle between two shots' ways, in radians.
    static func turn(_ a: CameraShot, _ b: CameraShot, axis: SIMD3<Float>) -> Float {
        acos(min(max(simd_dot(a.back(axis: axis), b.back(axis: axis)), -1), 1))
    }

    /// Whether `next` after `last` reads as a cut: it turns by `leastTurn` or changes size.
    static func reads(_ next: CameraShot, after last: CameraShot, axis: SIMD3<Float>) -> Bool {
        next.size != last.size || turn(last, next, axis: axis) >= leastTurn
    }

    /// The next shot after `last`, drawn from `random`: one of `views`, each from its side of
    /// where the camera is or the opposite one, at a cut size, while a shape shows; a free way
    /// otherwise. Only shots that read as a cut are drawn, unless `jumpCut` asks for a turn
    /// under `leastTurn` at the same size and way off the axis.
    static func next(
        after last: CameraShot, views: [ShapeView], axis: SIMD3<Float>,
        random: inout SeededRandom, jumpCut: Bool = false
    ) -> CameraShot {
        if jumpCut {
            var shot = last
            let range = jumpCutTurn
            let turn = range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
            shot.around += random.next() < 0.5 ? turn : -turn
            return shot
        }
        var candidates: [CameraShot] = []
        if views.isEmpty {
            for _ in 0..<4 {
                let range = freeOffAxis
                let offAxis =
                    range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
                let around = last.around + (random.next() * 2 - 1) * .pi
                for size in cutSizes {
                    candidates.append(CameraShot(size: size, offAxis: offAxis, around: around))
                }
            }
        } else {
            for view in views {
                for flip: Float in [0, .pi] {
                    for size in cutSizes {
                        candidates.append(
                            CameraShot(
                                size: size, offAxis: view.offAxis,
                                around: last.around + view.side + flip,
                                viewDistance: view.distance))
                    }
                }
            }
        }
        // A change of size always reads, so some candidate does.
        let reading = candidates.filter { reads($0, after: last, axis: axis) }
        precondition(!reading.isEmpty, "no shot reads as a cut after \(last)")
        return reading[min(Int(random.next() * Float(reading.count)), reading.count - 1)]
    }
}
