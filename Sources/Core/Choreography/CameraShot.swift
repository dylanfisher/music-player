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
    /// The sizes a cut picks among, close twice as likely as each other (ADR 0502): the kick
    /// read in round 9's praised close shots; `inside` is asked for by name.
    static let cutSizes: [Size] = [.far, .full, .close, .close]
    /// The sizes, evenly, under Praised Leanings off.
    static let evenSizes: [Size] = [.far, .full, .close]
    /// Off the axis a shot without a shape's views stays this far from either pole.
    static let freeOffAxis: ClosedRange<Float> = 0.35...(Float.pi - 0.35)
    /// A jump cut's turn around the axis, under `leastTurn`.
    static let jumpCutTurn: ClosedRange<Float> = 0.15...0.35

    /// The unit way from the subject to the eye, about `axis`.
    func back(axis: SIMD3<Float>) -> SIMD3<Float> {
        let (unit, side, third) = Self.basis(axis)
        return cos(offAxis) * unit + sin(offAxis) * (cos(around) * side + sin(around) * third)
    }

    /// The formation's axis and the two ways across it that `around` turns between.
    fileprivate static func basis(
        _ axis: SIMD3<Float>
    ) -> (SIMD3<Float>, SIMD3<Float>, SIMD3<Float>) {
        let unit = FlockSpace.formationAxis(axis)
        let other: SIMD3<Float> = abs(unit.y) < 0.9 ? SIMD3(0, 1, 0) : SIMD3(1, 0, 0)
        let side = simd_normalize(simd_cross(unit, other))
        return (unit, side, simd_cross(unit, side))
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
    /// where the camera is or the opposite one, at one of `sizes`, while a shape shows; a free
    /// way otherwise. Only shots that read as a cut are drawn, and of those the ones that turn
    /// by `turning` or more where some do, unless `jumpCut` asks for a turn under `leastTurn`
    /// at the same size and way off the axis.
    static func next(
        after last: CameraShot, views: [ShapeView], axis: SIMD3<Float>,
        random: inout SeededRandom, jumpCut: Bool = false, sizes: [Size] = cutSizes,
        turning: Float = 0
    ) -> CameraShot {
        if jumpCut {
            var shot = last
            let range = jumpCutTurn
            let turn = range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
            shot.around += random.next() < 0.5 ? turn : -turn
            return shot
        }
        var candidates: [CameraShot] = []
        if !views.isEmpty {
            candidates = shots(of: views, after: last, axis: axis, sizes: sizes, turning: turning)
        } else {
            for _ in 0..<4 {
                let range = freeOffAxis
                let offAxis =
                    range.lowerBound + (range.upperBound - range.lowerBound) * random.next()
                let around = last.around + (random.next() * 2 - 1) * .pi
                for size in sizes {
                    candidates.append(CameraShot(size: size, offAxis: offAxis, around: around))
                }
            }
            candidates = reading(candidates, after: last, axis: axis, turning: turning)
        }
        precondition(!candidates.isEmpty, "no shot reads as a cut after \(last)")
        return candidates[min(Int(random.next() * Float(candidates.count)), candidates.count - 1)]
    }

    /// The shots of `views` that read as a cut after `last`, each from its side of where the
    /// camera is or the opposite one, at one of `sizes`.
    static func shots(
        of views: [ShapeView], after last: CameraShot, axis: SIMD3<Float>, sizes: [Size],
        turning: Float
    ) -> [CameraShot] {
        var candidates: [CameraShot] = []
        for view in views {
            for flip: Float in [0, .pi] {
                for size in sizes {
                    candidates.append(
                        CameraShot(
                            size: size, offAxis: view.offAxis,
                            around: last.around + view.side + flip, viewDistance: view.distance))
                }
            }
        }
        return reading(candidates, after: last, axis: axis, turning: turning)
    }

    /// Those of `candidates` that read as a cut after `last`, and of them the ones that turn by
    /// `turning` or more where some do. A change of size always reads, so some candidate does;
    /// with one size, a view's other side turns by twice its way off the axis.
    private static func reading(
        _ candidates: [CameraShot], after last: CameraShot, axis: SIMD3<Float>, turning: Float
    ) -> [CameraShot] {
        let reading = candidates.filter { reads($0, after: last, axis: axis) }
        let turned = reading.filter { turn(last, $0, axis: axis) >= turning }
        return turned.isEmpty ? reading : turned
    }
}

extension CameraShot {
    /// The shot whose way back is `way` about `axis`, at `size`: `back(axis:)` undone.
    init(way: SIMD3<Float>, axis: SIMD3<Float>, size: Size) {
        let (unit, side, third) = Self.basis(axis)
        let way = simd_normalize(way)
        self.init(
            size: size, offAxis: acos(min(max(simd_dot(way, unit), -1), 1)),
            around: atan2(simd_dot(way, third), simd_dot(way, side)))
    }
}

extension Formation {
    /// The views a cut's shot lands on (99v2b): the shape's own (rule 16); none for the jet
    /// and the terrains, whose field form's camera stands where the shape reads (ADR 0287),
    /// so their cuts turn as before, and none for the formations with no shape of their own;
    /// none for the mirror, whose planes show only under the treatment, which frames them
    /// (ADR 0351), nor for the columns and the rings, whose old looks' cuts turn as before.
    var shotViews: [ShapeView] {
        switch self {
        case .fountain, .waveTerrain, .landscape, .mirror, .columns, .rings: []
        default: views
        }
    }
}

extension CameraCuts.Moment {
    /// The moment with the beat `clock` expects: due in the frame of `dt` that contains it
    /// (`ShotMove.fires`), and a bar's when it starts one; none while the clock isn't locked.
    func expecting(_ clock: BeatClock, dt: Float) -> Self {
        guard clock.isLocked else { return self }
        var moment = self
        let timeToBeat = (1 - clock.phase) * clock.beatSeconds
        let due = ShotMove.fires(timeToBeat: timeToBeat, dt: dt)
        moment.timeToBeat = timeToBeat
        moment.beatDue = due
        moment.barDue = due && (clock.beats + 1) % Director.barBeats == 0
        return moment
    }
}
