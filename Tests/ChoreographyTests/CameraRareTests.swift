import Testing
import simd

@testable import Choreography

/// The camera's rare moves and its memory of a section (ADR 0583).
@Suite struct CameraRareTests {
    static let dt: Float = 1 / 60
    static let large = CameraRare.Moment(
        energy: 0.8, calm: 0, large: 1, passes: true, room: .infinity, bar: 2)

    /// Each move, run through the rig: the pose of each frame, from a seed that draws it.
    static func poses(_ kind: CameraRare.Kind) -> [CameraRig.Pose] {
        var rare = CameraRare(seed: 5)
        let started = rare.start(kind, large)
        #expect(started)
        var rig = CameraRig()
        var inputs = CameraRig.Inputs()
        (inputs.dt, inputs.orbits) = (dt, false)
        inputs.move.elevation = 0.4
        return (0..<900).map { _ in
            rare.step(dt: dt, cut: false, standsUp: false)
            inputs.move.rare = rare.frame
            return rig.step(inputs)
        }
    }

    @Test(arguments: CameraRare.Kind.allCases)
    func aMoveIsOneSmoothTurnThatEndsWhereTheFormReads(_ kind: CameraRare.Kind) throws {
        let poses = Self.poses(kind)
        let eyes = poses.map(\.camera.eye)
        let speeds = zip(eyes, eyes.dropFirst()).map { ($1 - $0) / Self.dt }
        let jolts = zip(speeds, speeds.dropFirst()).map { simd_length($1 - $0) / Self.dt }
        // It leaves and arrives at rest, with no step between.
        #expect(try #require(jolts.max()) < 4)
        #expect(simd_length(try #require(speeds.last)) < 1e-3)
        let (from, to) = (try #require(poses.first).camera, try #require(poses.last).camera)
        let side = simd_dot(from.back, to.back)
        // From the same place, or the far side of it, at the same distance.
        #expect(abs(side - (kind == .roll ? 1 : -1)) < 1e-3)
        #expect(abs(simd_length(to.eye) - simd_length(from.eye)) < 1e-3)
        let near = try #require(eyes.map { simd_length($0) }.min())
        #expect(kind == .pass ? near < 0.6 * FlockSpace.sphereRadius : near > 2.9)
        if kind == .pass {
            // Inside the body only for a moment, with the middle always ahead of the eye.
            let inside = eyes.filter { simd_length($0) < 0.8 * FlockSpace.sphereRadius }
            #expect(Float(inside.count) * Self.dt < 2.5)
            #expect(poses.allSatisfy { simd_dot($0.camera.eye, $0.camera.back) > 0 })
        }
    }

    @Test func tracksLeanTheirOwnWayAndSomeToNone() {
        let tracks = (1...200 as ClosedRange<UInt32>).map { CameraRare(seed: $0).leans }
        #expect(CameraRare(seed: 7).leans == tracks[6])
        let without = tracks.filter { $0.allSatisfy { $0 < 0.05 } }.count
        #expect(without > 5 && without < 60)
    }

    @Test func aFormWithAnUpBringsTheViewLevel() {
        var rare = CameraRare(seed: 5)
        let started = rare.start(.over, Self.large)
        #expect(started)
        for _ in 0..<900 { rare.step(dt: Self.dt, cut: false, standsUp: false) }
        #expect(abs(rare.frame.turn.angle - .pi) < 0.01)
        for _ in 0..<900 { rare.step(dt: Self.dt, cut: false, standsUp: true) }
        #expect(!rare.frame.isTurned)
    }

    /// With the lever at 0 the cuts' frame has no turn, and no section is remembered.
    @Test func nothingIsDrawnWithTheLeverAtZero() {
        var cuts = CameraCuts(seed: 5)
        for index in 0..<(256 * CameraTierTests.framesPerBeat) {
            var moment = CameraTierTests.moment(index, hardness: 0.4, calm: 0.1)
            (moment.travels, moment.passes) = (true, true)
            let frame = cuts.step(dt: CameraTierTests.dt, moment: moment, rate: 1)
            #expect(frame.rare == CameraRare.Frame())
        }
        #expect(cuts.rare.count == 0)
    }

    /// Over many tracks a return comes back in each way and as something new, and some tracks
    /// remember nothing.
    @Test func aReturnIsOneOfSeveralThings() {
        let roles = [
            Score.Role(arc: .opening), Score.Role(arc: .rising), Score.Role(arc: .peak),
            Score.Role(arc: .after),
        ]
        var recalls: [CameraMemory.Recall: Int] = [:]
        for seed in 1...200 as ClosedRange<UInt32> {
            let plan = CameraPlan.lay(
                score: CameraPlanTests.score(
                    starts: [0, 30, 60, 90], roles: roles, roots: [nil, nil, nil, 1], seed: seed),
                beatSeconds: 0.5)
            let pick = plan.pick(at: 100, phraseSeconds: 8, remembering: true)
            recalls[pick.visit!.recall, default: 0] += 1
            if pick.visit!.recall == .same {
                #expect(pick.pattern == plan.sections[1].pattern)
                #expect(pick.sizes == plan.sections[1].sizes)
            }
        }
        #expect(
            CameraMemory.Recall.allCases.allSatisfy { recalls[$0, default: 0] > 5 }, "\(recalls)")
        #expect(recalls[.new]! > 80 && recalls[.new]! < 170, "\(recalls)")
    }

    @Test func aMirroredReturnTakesItsMovesTheOtherWay() {
        var memory = CameraMemory()
        memory.enter(CameraMemory.Visit(section: 0, root: nil))
        memory.noted(CameraCourse.Move(turn: 1, elevation: 0.3, distance: 0.8))
        memory.noted(.roll)
        memory.enter(CameraMemory.Visit(section: 2, root: 0, recall: .mirrored))
        let (kind, move, after) = (memory.takeRare(), memory.take(), memory.take())
        #expect(kind == .roll && after == nil)
        #expect(move == CameraCourse.Move(turn: -1, elevation: 0.3, distance: 0.8))
        memory.enter(CameraMemory.Visit(section: 3, root: 0, recall: .new))
        let new = (memory.take(), memory.takeRare())
        #expect(new.0 == nil && new.1 == nil)
    }
}
