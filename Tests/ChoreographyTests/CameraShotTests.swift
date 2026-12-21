import Foundation
import Testing
import simd

@testable import Choreography

/// Shots (99v2b, ADR 0315): a subject, a size and a way about the formation's axis.
@Suite struct CameraShotTests {
    static let axis = simd_normalize(SIMD3<Float>(0.3, 1, -0.2))

    /// `count` shots in a row for `views` from `seed`.
    static func shots(
        _ views: [ShapeView], seed: UInt32, count: Int = 300, jumpCut: Bool = false
    ) -> [CameraShot] {
        var random = SeededRandom(seed: seed)
        var shots = [CameraShot(offAxis: 1, around: 0)]
        for _ in 0..<count {
            shots.append(
                CameraShot.next(
                    after: shots[shots.count - 1], views: views, axis: axis, random: &random,
                    jumpCut: jumpCut))
        }
        return shots
    }

    /// While a shape shows, every shot is one of its views that read (rule 16): its way off
    /// the axis and its distance are a view's. Mutation: a shot's `offAxis` drawn freely in
    /// place of the view's.
    @Test func aShapesShotsAreItsViews() {
        for formation in Formation.allCases where !formation.views.isEmpty {
            let views = formation.views
            for shot in Self.shots(views, seed: 3).dropFirst() {
                #expect(
                    views.contains {
                        $0.offAxis == shot.offAxis && $0.distance == shot.viewDistance
                    }, "\(formation): \(shot)")
            }
        }
    }

    /// No two shots in a row break the 30-degree rule unasked: each turns by 30° or changes
    /// size, with a shape's views and without, over many seeds. Mutation: drop the filter on
    /// `reads` in `next(after:)`.
    @Test func noCutBreaksTheThirtyDegreeRule() {
        let sets = Formation.allCases.map(\.views).filter { !$0.isEmpty } + [[]]
        for (index, views) in sets.enumerated() {
            for seed in UInt32(1)...8 {
                let shots = Self.shots(views, seed: seed * 31 + UInt32(index))
                for (last, next) in zip(shots, shots.dropFirst()) {
                    #expect(
                        next.size != last.size
                            || CameraShot.turn(last, next, axis: Self.axis)
                                >= CameraShot.leastTurn - 1e-4,
                        "\(last) to \(next)")
                }
            }
        }
    }

    /// A jump cut, asked for, turns under 30° at the same size and way off the axis.
    @Test func aJumpCutTurnsALittle() {
        let shots = Self.shots(Formation.torus.views, seed: 5, count: 50, jumpCut: true)
        for (last, next) in zip(shots, shots.dropFirst()) {
            let turn = CameraShot.turn(last, next, axis: Self.axis)
            #expect(turn < CameraShot.leastTurn && turn > 0.05 && next.size == last.size)
        }
    }

    /// A cut lands close about twice as often as far (ADR 0502), with a shape's views and
    /// without, and the sections held back before a track's peak take close too. Fails with
    /// the even sizes.
    @Test func cutsLandCloseTwiceAsOftenAsFar() {
        for views in [Formation.torus.views, []] {
            let shots = (UInt32(1)...4).flatMap { Self.shots(views, seed: $0).dropFirst() }
            let close = Float(shots.filter { $0.size == .close }.count)
            let far = Float(shots.filter { $0.size == .far }.count)
            #expect(close > 1.5 * far && close < 2.7 * far, "\(close) close, \(far) far")
        }
        #expect(CameraPlan.heldSizes.contains(.close) && !CameraPlan.heldSizes.contains(.far))
    }

    /// The same seed draws the same shots, and another seed others.
    @Test func shotsAreSeeded() {
        let views = Formation.helix.views
        #expect(Self.shots(views, seed: 9) == Self.shots(views, seed: 9))
        #expect(Self.shots(views, seed: 9) != Self.shots(views, seed: 10))
    }
}
