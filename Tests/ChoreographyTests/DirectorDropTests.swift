import Foundation
import TestSupport
import Testing

@testable import Analysis
@testable import Choreography

/// When a planned drop fires and which drops take the picture over (99v-a), on the hand-built
/// maps of `DirectorPhraseTests`.
@Suite(.largeStack) struct DirectorDropTests {
    static let beat = SongPlanTests.beat

    /// A map of 20 s whose largest drop starts at `at` after a part of `before`, rising `rise`
    /// into it, with sure bars, a deep map with `moments`, or with no bars when `bars` is false.
    static func map(
        before: SongSection.Kind, at: Double = 10, rise: Float = 0.5,
        moments: [DeepMap.Moment] = [], bars: Bool = true
    ) -> SongMap {
        var map = DirectorPhraseTests.map(
            duration: 20,
            [
                SongPlanTests.Part(start: 0, kind: before, intensity: 0.4),
                SongPlanTests.Part(start: at, kind: .drop, intensity: 0.95, dropRank: 1),
            ]
        ) {
            var deep = DirectorPhraseTests.deep(
                grid: $0.beats!, phraseFirstBar: 0, downbeat: 0.9, moments: moments,
                sections: $0.sections)
            if !bars { deep.bars = nil }
            return deep
        }
        map.sections[1].rise = rise
        return map
    }

    /// The seconds of the first burst, and the formation and the last drop's move a beat
    /// after it, playing `map` from 2 s before `at` to 6 s after.
    static func drop(_ map: SongMap, at: Double = 10) throws -> (
        seconds: Double, formation: Formation, move: DropMove?
    ) {
        let fps = 20.0
        var director = DirectorPhraseTests.director(map, at: at - 2)
        var burst: Double?
        for index in 1...Int(8 * fps) {
            let time = at - 2 + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: TuningValues.dropMoves, position: time)
            if burst == nil, direction.burst > 0 { burst = time }
            if let burst, time >= burst + beat { break }
        }
        return (try #require(burst), director.looks.look.formation, director.dropMoves.last)
    }

    /// A drop whose boundary falls 1.7 s before a sure 2.5 s rest, as Chubrub's does, fires
    /// on the beat where the music comes back, not at the boundary; an unsure rest moves
    /// nothing.
    @Test func aDropFiresWhereTheMusicComesBackAfterItsRest() throws {
        let back = 33 * Self.beat
        func stop(_ confidence: Float) -> DeepMap.Moment {
            DeepMap.Moment(
                kind: .stop, seconds: back - 2.5, endSeconds: back + 0.05, confidence: confidence)
        }
        let sure = try Self.drop(Self.map(before: .main, moments: [stop(0.81)]))
        #expect(abs(sure.seconds - back) <= 2 / 20, "\(sure)")
        let unsure = try Self.drop(Self.map(before: .main, moments: [stop(0.3)]))
        #expect(abs(unsure.seconds - 10) <= 2 / 20, "\(unsure)")
    }

    /// The largest drop takes over, and so gets a move, after a breakdown on sure bars, or out
    /// of a main part when it rises far into it 8 bars in; after an intro, rising as far under
    /// 6 bars in, or with no bars, it gets none and bursts into a look that isn't a takeover.
    @Test func onlyADropSomethingBuiltUpToTakesOver() throws {
        let built = try Self.drop(Self.map(before: .breakdown))
        #expect(built.move != nil, "\(built)")
        let late = 16 * Self.beat * 2
        let risen = try Self.drop(Self.map(before: .main, at: late, rise: 0.9), at: late)
        #expect(risen.move != nil, "\(risen)")
        for map in [
            Self.map(before: .intro), Self.map(before: .main, rise: 0.9),
            Self.map(before: .breakdown, bars: false),
        ] {
            let drop = try Self.drop(map)
            #expect(abs(drop.seconds - 10) <= 2 / 20, "\(drop)")
            #expect(drop.move == nil && drop.formation != .takeover, "\(drop)")
        }
    }

    /// Before the deep map is made, as in a first play's first seconds, nothing says whether
    /// a drop was built up to, so the largest takes over as it did before the deep map, and so
    /// gets a drop move (`DropMoves`).
    @Test func theLargestDropTakesOverBeforeTheDeepMap() throws {
        var map = Self.map(before: .intro)
        map.deep = nil
        let drop = try Self.drop(map)
        #expect(abs(drop.seconds - 10) <= 2 / 20, "\(drop)")
        #expect(drop.move != nil, "\(drop)")
    }

    /// A drop out of a rest of 2.5 s, 4 s or 8 s of silence, whose stop's end the map puts on
    /// the beat a tenth of a second early, bursts once, when the music comes back or within a
    /// beat of it: not into the silence, nor lost to the director's idling in it. The camera
    /// doesn't turn in the silence: the drop's section opens for it with the burst.
    @Test func aDropAfterASilentRestWaitsForTheMusic() {
        let fps = 20.0
        let back = 33 * Self.beat + 0.1
        let silence = LiveFeatures(bands: .zero, level: 0, onsets: .zero, isTapped: true)
        // A section's start always starts the camera's moves.
        var base = TuningValues.dropMoves
        base[.cameraCuts] = 1
        for rest in [2.5, 4, 8] {
            let stop = DeepMap.Moment(
                kind: .stop, seconds: back - rest, endSeconds: back, confidence: 0.81)
            let map = Self.map(before: .main, at: back - rest, moments: [stop])
            let from = back - rest - 6
            var director = DirectorPhraseTests.director(map, at: from)
            var (bursts, turned) = ([Double](), [Double]())
            var camera = CameraCuts.Frame()
            for index in 1...Int((rest + 8) * fps) {
                let time = from + Double(index) / fps
                let silent = time >= back - rest && time < back
                let direction = director.step(
                    features: silent ? silence : DirectorTests.hard(time), occupancy: nil,
                    dt: Float(1 / fps), base: base, position: time)
                if direction.burst > 0 { bursts.append(time) }
                let turn = (direction.camera.angle, direction.camera.elevation)
                if silent, direction.camera.cut || turn != (camera.angle, camera.elevation) {
                    turned.append(time)
                }
                camera = direction.camera
            }
            #expect(turned.isEmpty, "\(rest) s: \(turned)")
            #expect(bursts.count == 1, "\(rest) s: \(bursts)")
            #expect(
                bursts.allSatisfy { $0 >= back && $0 <= back + Self.beat }, "\(rest) s: \(bursts)")
        }
    }

    /// The same 4 s rest over a held sound, its level low but never silent: the drop doesn't
    /// wait for the music, it fires on time, at the stop's end snapped to the beat.
    @Test func aDropAfterARestOverAHeldSoundFiresOnTime() {
        let fps = 20.0
        let (back, rest) = (33 * Self.beat + 0.1, 4.0)
        let held = LiveFeatures(
            bands: SIMD16(repeating: 0.2), level: 0.2, onsets: .zero, isTapped: true)
        let stop = DeepMap.Moment(
            kind: .stop, seconds: back - rest, endSeconds: back, confidence: 0.81)
        let map = Self.map(before: .main, at: back - rest, moments: [stop])
        let from = back - rest - 6
        var director = DirectorPhraseTests.director(map, at: from)
        var bursts: [Double] = []
        for index in 1...Int((rest + 8) * fps) {
            let time = from + Double(index) / fps
            let direction = director.step(
                features: time >= back - rest && time < back ? held : DirectorTests.hard(time),
                occupancy: nil, dt: Float(1 / fps), base: TuningValues.dropMoves, position: time)
            if direction.burst > 0 { bursts.append(time) }
        }
        let onTime = 33 * Self.beat
        #expect(bursts.count == 1, "\(bursts)")
        #expect(bursts.allSatisfy { $0 >= onTime && $0 <= onTime + 2 / fps }, "\(bursts)")
    }

    /// The map whose drop at 10 s the deep map times from the end of a sure rest at 14.4 s.
    static let restedDrop = map(
        before: .main,
        moments: [
            DeepMap.Moment(
                kind: .stop, seconds: 33 * beat - 2.5, endSeconds: 33 * beat + 0.05,
                confidence: 0.81)
        ])

    /// Plays `restedDrop` from `from` for 10 s, on its first part until the deep map arrives
    /// at `arrives`: the bursts' seconds, the phrases begun after the deep map, the beat
    /// count just before and after it arrives, and the director.
    static func playIntoDeepMap(from: Double, arrives: Double) -> (
        bursts: [Double], phrases: [Double], beats: (before: Int, after: Int),
        director: Director
    ) {
        var first = restedDrop
        first.deep = nil
        let fps = 20.0
        var director = DirectorPhraseTests.director(first, at: from)
        var (bursts, phrases) = ([Double](), [Double]())
        var phraseAt = director.phraseAt
        var beats = (before: 0, after: 0)
        for index in 1...Int(10 * fps) {
            let time = from + Double(index) / fps
            if abs(time - arrives) < 1e-9 {
                beats.before = director.clock.beats
                director.useMap(restedDrop)
            }
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: TuningValues.dropMoves, position: time)
            if abs(time - arrives) < 1e-9 { beats.after = director.clock.beats }
            if direction.burst > 0 { bursts.append(time) }
            if director.phraseAt != phraseAt, time > arrives { phrases.append(time) }
            phraseAt = director.phraseAt
        }
        return (bursts, phrases, beats, director)
    }

    /// The deep map arriving 2 s after the drop fired at its boundary, before the rest the deep
    /// map times it from: the drop doesn't fire again, the beat count runs on without a jump,
    /// and the next phrase is the deep map's next downbeat, bar 9, not the 16-beat count's.
    @Test func theDeepMapArrivingMidTrackPlansOnWithoutAJump() throws {
        let played = Self.playIntoDeepMap(from: 8, arrives: 12)
        #expect(
            played.bursts.count == 1 && abs(played.bursts[0] - 10) <= 2 / 20.0, "\(played.bursts)")
        #expect((0...1).contains(played.beats.after - played.beats.before), "\(played.beats)")
        let downbeat = 32 * Self.beat
        #expect(abs((played.phrases.first ?? 0) - downbeat) <= 2 / 20.0, "\(played.phrases)")
        #expect(played.director.log.lines.contains { $0.contains("deep map: 138 BPM") })
    }

    /// A first part that starts playing at 11 s, past the drop's boundary, fires nothing
    /// there, so the deep map arriving after it still fires the drop at the rest's end.
    @Test func aDropTheFirstPartPassedUnfiredFiresOnTheDeepMap() {
        let bursts = Self.playIntoDeepMap(from: 11, arrives: 11.2).bursts
        #expect(bursts.count == 1, "\(bursts)")
        #expect(bursts.allSatisfy { abs($0 - 14.4) <= 2 / 20.0 }, "\(bursts)")
    }

    /// A frame after a drop's burst: the seconds since it, the look's takeover share, its
    /// look and how far it has eased in, and the macro-event's weight.
    struct After {
        var since: Double
        var takeover: Float
        var look: Look
        var formation: Formation { look.formation }
        var progress: Float
        var macro: Float
        /// The burst and the bar accent's shock this step, and whether the burst starts its
        /// shock in the flock.
        var burst: Float
        var shock: Float
        var burstShock = true
        /// The camera's distance before its floor, and after it as the renderer floors it, for
        /// a flock whose reach is `reach`, `reach(macro:)`, counted as the renderer counts it.
        var distance: Float
        var floored: Float
        var reach: Float
        /// How much the frame keeps the camera outside the flock (`CameraFloor.outside`), which
        /// the renderer's floor and the body's aim follow.
        var outside: Float
        var fieldOfView: Float
        /// The macro-event's frame, and how far the renderer frames the gathered mass.
        var held: MacroEvents.Frame
        var compression: Float
    }

    /// The reach the GPU would measure of a flock pulled `macro` of the way from the whole
    /// sphere into a macro-event's sphere, even through each: the radius holding
    /// `CameraFloor.reachShare` of it.
    static func reach(macro: Float) -> Float {
        let whole = FlockSpace.sphereRadius
        let radius = whole + (MacroEvents.sphereRadius - whole) * macro
        return radius * cbrt(CameraFloor.reachShare)
    }

    /// `map`'s largest drop at 10 s, played from `lead` seconds before it with the first seed
    /// after `after` that gives it `move`, `fps` frames a second from its burst to `beats`
    /// after; out of `look` held from the start, if given. Returns the frames and the seed.
    static func played(
        _ move: DropMove, _ map: SongMap = map(before: .breakdown), from look: Look? = nil,
        lead: Double = 2, after: UInt32 = 0, beats: Double = 12, fps: Double = 20
    ) throws -> [After] {
        try seeded(move, map, from: look, lead: lead, after: after, beats: beats, fps: fps).frames
    }

    static func seeded(
        _ move: DropMove, _ map: SongMap = map(before: .breakdown), from look: Look? = nil,
        lead: Double = 2, after: UInt32 = 0, beats: Double = 12, fps: Double = 20
    ) throws -> (frames: [After], seed: UInt32, director: Director, time: Double) {
        for seed in after + 1...after + 30 {
            var director = DirectorPhraseTests.director(map, seed: seed, at: 10 - lead)
            if let look {
                var random = SeededRandom(seed: seed)
                _ = director.looks.hold(look, over: 1, random: &random)
            }
            var frames: [After] = []
            var burst: Double?
            var floor = CameraFloor()
            // The renderer's count, as it samples it (`CameraFloor.counts`): taken on a
            // frame's steer, read on the next.
            var (measured, taken, countedAt): (Float?, Float?, Float) = (nil, nil, -.infinity)
            let steps = Int((lead + beats * beat + 1) * fps)
            for index in 1...steps {
                let time = 10 - lead + Double(index) / fps
                let direction = director.step(
                    features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                    base: TuningValues.dropMoves, position: time)
                (measured, taken) = (taken ?? measured, nil)
                floor.follow(measured, compression: direction.compression, dt: Float(1 / fps))
                let reach = Self.reach(macro: direction.macro.weight)
                if CameraFloor.counts(
                    since: Float(time) - countedAt, compression: direction.compression)
                {
                    (taken, countedAt) = (reach, Float(time))
                }
                let distance = CameraFraming.distance(of: direction, base: TuningValues.dropMoves)
                let outside = CameraFloor.outside(
                    direction.look.shape, organic: direction.shapeOrganic)
                let floored = floor.framed(
                    distance, fieldOfView: direction.fieldOfView, outside: outside,
                    fill: floor.fill(
                        nearer: direction.body.nearer, calm: direction.ambience.calm,
                        hardness: direction.body.hardness),
                    compression: direction.compression)
                if burst == nil, direction.burst > 0 {
                    burst = time
                    if director.dropMoves.last != move { break }
                }
                guard let burst else { continue }
                frames.append(
                    After(
                        since: time - burst, takeover: direction.look.shape.takeover,
                        look: director.looks.look,
                        progress: director.looks.progress, macro: direction.macro.weight,
                        burst: direction.burst, shock: direction.shock,
                        distance: distance, floored: floored, reach: reach, outside: outside,
                        fieldOfView: direction.fieldOfView, held: direction.macro,
                        compression: direction.compression))
                frames[frames.count - 1].burstShock = direction.burstShock
            }
            if !frames.isEmpty { return (frames, seed, director, 10 - lead + Double(steps) / fps) }
        }
        throw DropError.noSeed(move)
    }

    enum DropError: Error { case noSeed(DropMove) }

    /// Over a run of twenty drops no move comes twice running and each comes; a restart with
    /// the same seed picks the same, and a drop picked again, as a plan made again mid-track
    /// fires it, keeps its move without counting as the last.
    @Test func dropMovesNeverRepeatAndReplayFromTheSeed() {
        func picks(_ moves: inout DropMoves) -> [DropMove] {
            (0..<20).map { section in
                moves.pick(
                    for: SongPlan.Event(
                        kind: .drop(rank: section + 1), seconds: Double(section) * 30,
                        section: section, size: section % 3 == 0 ? 1 : SongPlan.lesserSize),
                    at: DropMoves.Moment(
                        size: section % 3 == 0 ? 1 : SongPlan.lesserSize,
                        formation: section % 2 == 0 ? .takeover : .sphere,
                        fieldActive: section == 5))
            }
        }
        var moves = DropMoves(seed: 7)
        let first = picks(&moves)
        for (a, b) in zip(first, first.dropFirst()) { #expect(a != b, "\(first)") }
        #expect(Set(first) == Set(DropMove.allCases), "\(first)")
        let last = moves.last
        #expect(picks(&moves) == first)
        #expect(moves.last == last)
        moves.startTrack(seed: 7)
        #expect(picks(&moves) == first)
    }

    /// The zoom's takeover comes in as its sphere bursts and is gone a bar after that, so the
    /// camera is back from the takeover's distance by then, on a dense look: over the first
    /// three seeds that zoom, where the looks that fill the frame would bring a spread one.
    @Test func theDropsZoomIsGoneWithinABarOntoADenseLook() throws {
        var after: UInt32 = 0
        for _ in 0..<3 {
            let opens = Double(MacroEvents.zoomBeats)
            let (frames, seed, _, _) = try Self.seeded(
                .zoom, lead: 1, after: after, beats: opens + 5)
            after = seed
            #expect(
                frames.contains { $0.since <= (opens + 2) * Self.beat && $0.takeover >= 0.9 })
            let gone = frames.filter {
                $0.since >= (opens + Double(Director.barBeats)) * Self.beat + 0.05
            }
            #expect(!gone.isEmpty)
            #expect(gone.allSatisfy { $0.takeover == 0 && $0.formation != .takeover })
            #expect(
                gone.allSatisfy { DropMoves.dense.contains($0.formation) },
                "\(seed): \(gone.last!.look)")
        }
    }

    /// A compression's camera closes in as its sphere gathers, to where the sphere runs past
    /// the frame's edges, and eases back out once it lets go, so the flock bursts out past
    /// them.
    @Test func aCompressionsCameraClosesInWithItAndBacksOut() throws {
        let frames = try Self.played(.compress)
        let fieldOfView = TuningValues.dropMoves.float(.fieldOfView)
        let wanted =
            MacroEvents.sphereRadius / sin(atan(DropMoves.compressFill * tan(fieldOfView / 2)))
        let held = frames.filter { $0.since >= 3 * Self.beat && $0.since <= 8 * Self.beat }
        #expect(!held.isEmpty && held.allSatisfy { $0.distance < 1.15 * wanted })
        let last = try #require(frames.last)
        let nearest = held.map(\.distance).max() ?? 0
        #expect(last.distance > 1.5 * nearest, "\(nearest) to \(last.distance)")
    }

    /// As a compression gathers and holds, the camera as the renderer frames it, after the
    /// floor and on the reach counted as the renderer counts it, follows the mass: from half a
    /// beat after the drop it takes over half the frame's height as the camera glides in, and from a beat and a quarter to the
    /// release the frame's height to 1.3 of it, cut by the top and bottom, its limb at the
    /// sides. The floor, which follows the spread flock's reach over seconds, gives way to it,
    /// and the body's aim with it.
    @Test func aCompressionsMassFillsTheFrameThroughTheFloor() throws {
        // At the renderer's frame rate, whose counts it reads a frame late.
        let frames = try Self.played(.compress, lead: 1, beats: 8.2, fps: 60)
        func fill(_ frame: After) -> Float {
            tan(asin(min(frame.reach / frame.floored, 1))) / tan(frame.fieldOfView / 2)
        }
        let gathering = frames.filter { $0.since >= Self.beat / 2 && $0.since < 1.25 * Self.beat }
        let held = frames.filter {
            $0.since >= 1.25 * Self.beat && $0.since <= 8 * Self.beat - 0.05
        }
        try #require(!gathering.isEmpty && !held.isEmpty)
        for frame in gathering {
            #expect(fill(frame) >= 0.55, "\(frame.since) s: \(fill(frame))")
        }
        for frame in held {
            #expect(fill(frame) >= 1 && fill(frame) <= 1.3, "\(frame.since) s: \(fill(frame))")
        }
        // The floor and the body's aim give way, so the compression's own aim places the mass.
        #expect(held.allSatisfy { $0.outside < 0.05 }, "\(held.map(\.outside).max()!)")
    }

    /// A compression puts the mass off center, either side, drawn per drop and the same again
    /// from the seed, and the director hands it to the renderer through the hold.
    @Test func aCompressionsMassIsNeverDeadCenter() throws {
        var (_, _, director, time) = try Self.seeded(.compress, beats: 3)
        time += 0.05
        let direction = director.step(
            features: DirectorTests.hard(time), occupancy: nil, dt: 0.05,
            base: TuningValues.dropMoves,
            position: time)
        try #require(director.macro.isCompressing)
        let aim = direction.compressionAim
        #expect(
            abs(aim.x) >= DropMoves.compressAim.lowerBound * direction.compression
                && direction.compression > 0.9, "\(aim)")
        var moves = DropMoves(seed: 7)
        let aims = (0..<12).map { section in
            moves.drawAim(
                for: SongPlan.Event(
                    kind: .drop(rank: 1), seconds: Double(section) * 30, section: section,
                    size: 1))
            return moves.aim
        }
        #expect(aims.allSatisfy { DropMoves.compressAim.contains(abs($0.x)) }, "\(aims)")
        #expect(aims.contains { $0.x < 0 } && aims.contains { $0.x > 0 }, "\(aims)")
        var again = DropMoves(seed: 7)
        again.drawAim(for: SongPlan.Event(kind: .drop(rank: 1), seconds: 0, section: 0, size: 1))
        #expect(again.aim == aims[0])
    }

    /// A drop whose move isn't a compression, come inside a compression's hold, lets it go, so
    /// the new look's shapes and the camera aren't held until the hold's end.
    @Test func aDropInsideACompressionsHoldLetsItGo() throws {
        var (_, _, director, time) = try Self.seeded(.compress, beats: 3)
        try #require(director.macro.isCompressing && director.dropMoves.closing > 0.9)
        // A drop's move is drawn by its section: the premise, a move that holds nothing, is
        // set rather than left to the draw.
        director.dropMoves.forced = .cut
        director.playDrop(
            SongPlan.Event(kind: .drop(rank: 2), seconds: time, section: 99, size: 1),
            over: 0, base: TuningValues.dropMoves)
        #expect(director.dropMoves.last != .compress && !director.macro.isCompressing)
        for _ in 1...Int(2 * Self.beat * 20) {
            time += 0.05
            _ = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: 0.05,
                base: TuningValues.dropMoves, position: time)
        }
        #expect(director.dropMoves.closing < 0.2, "\(director.dropMoves.closing)")
    }

    /// A new track mid-hold eases the compression's camera back out over about a beat, as the
    /// pull lets go, instead of jumping out on the frame.
    @Test func aNewTrackEasesACompressionOut() throws {
        var (_, _, director, time) = try Self.seeded(.compress, beats: 3)
        director.startTrack(nil)
        func step() -> Direction {
            time += 0.05
            return director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: 0.05,
                base: TuningValues.dropMoves, position: time)
        }
        #expect(step().compression > 0.8)
        for _ in 1...Int(3 * Self.beat * 20) { _ = step() }
        #expect(step().compression < 0.1)
    }

    /// A look's shapes and a field form's treatment, which light the flock as spread over
    /// them, give way while a compression's camera has closed in.
    @Test func aLooksShapesGiveWayToACompression() {
        var director = DirectorPhraseTests.director(Self.map(before: .breakdown), at: 5)
        var direction = director.step(
            features: DirectorTests.hard(5), occupancy: nil, dt: 0.05, base: TuningValues.dropMoves,
            position: 5)
        direction.shapeOrganic.a.x = 0.8
        direction.look.shape.shapes = ShapeMix(.galaxy)
        director.dropMoves.closing = 1
        director.stepDropMove(
            &direction, base: TuningValues.dropMoves, dt: 1e-4, beat: Float(Self.beat))
        #expect(direction.shapeOrganic.a.x < 0.01, "\(direction.shapeOrganic.a.x)")
        let weights = direction.look.shape.shapes.weights
        #expect(weights.sum() < 0.01, "\(weights)")
    }

    /// A zoom is dense from the drop: its sphere snapped shut within half a beat, with no
    /// takeover to loosen it, the camera framing the mass through the floor; it bursts open
    /// on the second beat into the takeover.
    @Test func aZoomSnapsShutBeforeItBurstsOpen() throws {
        let frames = try Self.played(.zoom, lead: 1, beats: 5)
        let shut = frames.filter { $0.since >= 0.5 * Self.beat && $0.since < 1.9 * Self.beat }
        try #require(!shut.isEmpty)
        for frame in shut {
            #expect(frame.held.kind == .sphere && frame.held.weight > 0.9, "\(frame.held)")
            #expect(frame.takeover == 0, "\(frame.since) s")
            #expect(frame.compression > 0.9 && frame.outside < 0.1, "\(frame.since) s")
        }
        #expect(shut.contains { $0.held.snap == 1 })
        let open = frames.filter { $0.since >= 2 * Self.beat + 0.4 }
        #expect(!open.isEmpty && open.allSatisfy { $0.held.weight < 0.05 })
        #expect(open.contains { $0.takeover > 0.5 }, "\(open.map(\.takeover))")
    }

    /// A shatter reaches the renderer through the floor: its clumps thrown apart with the snap
    /// within the first beat, slammed back together by the second, the mass framed on its
    /// measured reach with the floor given way, and let go a bar after the drop.
    @Test func aShatterThrowsTheClumpsApartAndSlamsThemBack() throws {
        let frames = try Self.played(.shatter, lead: 1, beats: 6)
        let first = frames.filter { $0.since >= 0.6 * Self.beat && $0.since < Self.beat }
        let slammed = frames.filter { $0.since >= 2 * Self.beat && $0.since < 3.8 * Self.beat }
        try #require(!first.isEmpty && !slammed.isEmpty)
        for frame in first + slammed {
            #expect(frame.held.kind == .shatter && frame.held.weight > 0.9, "\(frame.held)")
            #expect(frame.compression > 0.9 && frame.outside < 0.1, "\(frame.since) s")
        }
        #expect(first.allSatisfy { $0.held.divide > 0.9 && $0.held.snap == 1 })
        #expect(first.allSatisfy { MacroEvents.shatterClumps ~= $0.held.daughters })
        #expect(slammed.allSatisfy { $0.held.divide == 0 }, "\(slammed.map(\.held.divide))")
        let after = frames.filter { $0.since >= 4 * Self.beat + 0.4 }
        #expect(!after.isEmpty && after.allSatisfy { $0.held.weight < 0.05 })
    }

    /// Bands reach the renderer through the floor: their count jumps on each beat from the
    /// drop's, snapped, the mass framed on its measured reach with the floor given way, held
    /// two bars.
    @Test func theBandsCountJumpsOnEachBeat() throws {
        let frames = try Self.played(.bands, lead: 1, beats: 9)
        let counts = (0..<4).map { beat in
            frames.filter {
                $0.since >= (Double(beat) + 0.3) * Self.beat
                    && $0.since < (Double(beat) + 0.75) * Self.beat
            }.map(\.held.daughters)
        }
        #expect(counts.map { Set($0) } == MacroEvents.bandCounts.map { [$0] }, "\(counts)")
        let held = frames.filter { $0.since >= Self.beat && $0.since <= 7 * Self.beat }
        try #require(!held.isEmpty)
        for frame in held {
            #expect(frame.held.kind == .bands && frame.held.weight > 0.9, "\(frame.held)")
            #expect(frame.compression > 0.9 && frame.outside < 0.1, "\(frame.since) s")
        }
        #expect(held.contains { $0.held.snap == 1 })
        let after = frames.filter { $0.since >= 8 * Self.beat + 0.4 }
        #expect(!after.isEmpty && after.allSatisfy { $0.held.weight < 0.05 })
    }

    /// The shatter and the bands weigh as a cut out of a spread look, and as a compression
    /// none while a field takeover holds the flock, the next drop comes soon, or a macro-event
    /// gathers into the drop. The zoom, whose sphere can't snap shut then, weighs none while a
    /// field takeover holds the flock or a macro-event gathers into the drop, and with only
    /// the last drop's cut left able to run, the cut comes again.
    @Test func theShatterAndTheBandsWeighAsTheOthers() {
        let spread = DropMoves.Moment(size: 1, formation: .field, fieldActive: false)
        for move in [DropMove.shatter, .bands] {
            #expect(DropMoves.weight(move, spread) == DropMoves.weight(.cut, spread))
            var held = spread
            held.fieldActive = true
            #expect(DropMoves.weight(move, held) == 0)
            (held.fieldActive, held.dropSoon) = (false, true)
            #expect(DropMoves.weight(move, held) == 0)
            (held.dropSoon, held.gathering) = (false, true)
            #expect(DropMoves.weight(move, held) == 0)
        }
        var field = spread
        field.fieldActive = true
        #expect(DropMoves.weight(.zoom, field) == 0)
        (field.fieldActive, field.gathering) = (false, true)
        #expect(DropMoves.weight(.zoom, field) == 0)
        field.gathering = false
        #expect(DropMoves.weight(.zoom, field) > 0)
        var moves = DropMoves(seed: 7)
        let drop = { (section: Int) in
            SongPlan.Event(
                kind: .drop(rank: 1), seconds: Double(section), section: section, size: 1)
        }
        let held = DropMoves.Moment(size: 1, formation: .field, fieldActive: true)
        let picks = (0..<6).map { moves.pick(for: drop($0), at: held) }
        #expect(picks.allSatisfy { $0 == .cut }, "\(picks)")
    }

    /// The shockwave weighs as the shatter, held off where a held shape can't run; the morph
    /// as the cut, half out of a look already dense, but none under a field takeover.
    @Test func theMorphAndTheShockwaveWeighAsTheirKin() {
        let spread = DropMoves.Moment(size: 1, formation: .field, fieldActive: false)
        var dense = spread
        dense.formation = .torusKnot
        for moment in [spread, dense] {
            #expect(DropMoves.weight(.morph, moment) == DropMoves.weight(.cut, moment))
            #expect(DropMoves.weight(.shockwave, moment) == 1)
        }
        #expect(DropMoves.weight(.morph, dense) == DropMoves.cutFromDense)
        var held = spread
        for gate in 0..<3 {
            (held.fieldActive, held.dropSoon, held.gathering) = (gate == 0, gate == 1, gate == 2)
            #expect(DropMoves.weight(.shockwave, held) == 0, "\(gate)")
            #expect(DropMoves.weight(.morph, held) == (gate == 0 ? 0 : 1), "\(gate)")
        }
    }

    /// A morph eases the look over a beat, not on the drop's frame, to a dense form, over the
    /// first five seeds that morph: no takeover, no held shape, the camera outside. Its drop's
    /// burst starts no shock or scatter in the flock, and the renderer frames its form on the
    /// measured reach, through the floor, for two beats, easing back after.
    @Test func aMorphEasesOverABeatToADenseFormFramedFromOutside() throws {
        var after: UInt32 = 0
        for _ in 0..<5 {
            let played = try Self.seeded(.morph, after: after, beats: 4)
            after = played.seed
            let frames = played.frames
            let landed = try #require(frames.first { $0.since >= Self.beat + 0.1 })
            #expect(DropMoves.dense.contains(landed.formation), "\(played.seed): \(landed.look)")
            #expect(landed.progress == 1)
            let easing = frames.filter { $0.since > 0.1 && $0.since < 0.8 * Self.beat }
            #expect(!easing.isEmpty && easing.allSatisfy { $0.progress < 1 }, "\(played.seed)")
            #expect(
                frames.allSatisfy {
                    $0.takeover == 0 && $0.macro == 0 && $0.look.camera != .inside
                })
            let first = try #require(frames.first)
            #expect(first.burst > 0 && !first.burstShock)
            #expect(frames.dropFirst().allSatisfy { $0.burstShock })
            // The camera glides in over the first beat and a little more.
            let framed = frames.filter { $0.since > 1.4 * Self.beat && $0.since < 1.9 * Self.beat }
            #expect(!framed.isEmpty && framed.allSatisfy { $0.compression > 0.98 })
            let mass = CameraFloor.least(
                reach: try #require(framed.last).reach, fieldOfView: framed.last!.fieldOfView,
                fill: DropMoves.compressFill)
            #expect(abs(framed.last!.floored - mass) < 0.05 * mass, "\(framed.last!)")
            let later = frames.filter { $0.since > 3.5 * Self.beat }
            #expect(!later.isEmpty && later.allSatisfy { $0.compression < 0.5 })
        }
    }

    /// A morph's framing ends on a seek and on a new track: neither keeps the old drop's
    /// camera on the new place's flock.
    @Test func aSeekOrANewTrackEndsAMorphsFraming() throws {
        let played = try Self.seeded(.morph, beats: 0)
        for newTrack in [false, true] {
            var director = played.director
            try #require(director.dropMoves.framing > 0.3)
            let time = played.time + 30
            if newTrack { director.startTrack(nil, seed: played.seed) }
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: 0.05,
                base: TuningValues.dropMoves, position: time, seeks: newTrack ? 0 : 1)
            #expect(direction.compression == 0, "\(newTrack ? "new track" : "seek")")
        }
    }

    /// A shockwave's ball snaps shut within half a beat, its front a fifth of the way at half
    /// a beat and two fifths at a beat, snapped, the mass framed through the floor; it holds
    /// to six beats and lets go. Its drop's burst starts no shock in the flock: the front is
    /// its one shock. A compression's drop starts its burst's.
    @Test func aShockwavesFrontIsTheDropsOneShock() throws {
        let frames = try Self.played(.shockwave, lead: 1, beats: 7)
        let first = try #require(frames.first)
        #expect(first.burst > 0 && !first.burstShock, "\(first.burst)")
        #expect(frames.dropFirst().allSatisfy { $0.burstShock })
        let held = frames.filter { $0.since >= 0.5 * Self.beat && $0.since < 5.8 * Self.beat }
        try #require(!held.isEmpty)
        for frame in held {
            #expect(frame.held.kind == .shockwave && frame.held.weight > 0.9, "\(frame.held)")
            #expect(frame.compression > 0.9 && frame.outside < 0.1, "\(frame.since) s")
        }
        let travel = Double(MacroEvents.shockwaveTravelBeats) * Self.beat
        for frame in held where frame.since < travel {
            #expect(abs(Double(frame.held.divide) - frame.since / travel) < 0.05)
            #expect(frame.held.snap == 1 && (0...1).contains(frame.held.daughters))
        }
        let after = frames.filter { $0.since >= 6 * Self.beat + 0.4 }
        #expect(!after.isEmpty && after.allSatisfy { $0.held.weight < 0.05 })
        let compressed = try #require(try Self.played(.compress).first)
        #expect(compressed.burst > 0 && compressed.burstShock)
    }

    /// The zoom weighs half a cut's out of a spread look: the rare move.
    @Test func theZoomIsTheRareMove() {
        let moment = DropMoves.Moment(size: 1, formation: .field, fieldActive: false)
        #expect(DropMoves.weight(.zoom, moment) == 0.5 * DropMoves.weight(.cut, moment))
    }

    /// A compression pulls the flock into its sphere within a beat of the drop, holds it two
    /// bars and lets it go; neither it nor a cut takes over or takes the camera into the
    /// flock, so it doesn't zoom in. A cut is on a dense look, whole on the frame after the
    /// drop.
    @Test func aCompressionOrACutDropsWithNoZoom() throws {
        let compressed = try Self.played(.compress)
        func outside(_ frames: [After]) -> Bool {
            frames.allSatisfy {
                $0.takeover == 0 && $0.look.camera != .inside && $0.formation != .tunnel
            }
        }
        #expect(outside(compressed))
        let held = compressed.filter {
            $0.since >= Self.beat + 0.05 && $0.since <= 7 * Self.beat
        }
        #expect(!held.isEmpty && held.allSatisfy { $0.macro >= 0.9 }, "\(held.map(\.macro))")
        let after = compressed.filter { $0.since >= 8 * Self.beat + 0.4 }
        #expect(!after.isEmpty && after.allSatisfy { $0.macro < 0.05 }, "\(after.map(\.macro))")
        let cut = try Self.played(.cut)
        #expect(outside(cut))
        let next = try #require(cut.dropFirst().first)
        #expect(next.progress == 1 && DropMoves.dense.contains(next.formation), "\(next)")
    }

    /// A compression lets go after its 2-bar hold with no burst, the drop having had its own.
    @Test func aCompressionLetsGoWithNoBurst() throws {
        let after = try Self.played(.compress).filter { $0.since >= 7 * Self.beat }
        #expect(!after.isEmpty && after.allSatisfy { $0.burst == 0 }, "\(after.map(\.burst))")
    }

    /// The bars' accents land through a compression's hold, the drop's hardest bars. Played
    /// from 6 s before the drop, so the director's drive is up to the accents' by then.
    @Test func aCompressionKeepsTheBarAccents() throws {
        let held = try Self.played(.compress, lead: 6).filter { $0.macro >= 0.9 }
        #expect(held.contains { $0.shock > 0 })
    }

    /// A compression from a tunnel seen from inside takes the camera out of the flock.
    @Test func aCompressionFromInsideTheTunnelTakesTheCameraOut() throws {
        let inside = Look(
            formation: .tunnel, palette: .director, law: .director, camera: .inside,
            arrangement: .director, orbs: 0)
        let compressed = try Self.played(.compress, from: inside)
        let after = try #require(compressed.dropFirst().first)
        #expect(after.look.camera != .inside && after.formation != .tunnel, "\(after.look)")
    }

    /// A macro-event gathering into the drop gets no compression, which would hold its shape
    /// shut: over six seeds it lets go on the drop, into another move or none.
    @Test func aMacroEventGatheringIntoTheDropIsNotCompressed() throws {
        let map = Self.map(before: .breakdown)
        let from = 10 - 14 * Self.beat
        var moves: [DropMove?] = []
        for seed in 1...6 as ClosedRange<UInt32> {
            var director = DirectorPhraseTests.director(map, seed: seed, at: from)
            let drop = try #require(director.plan?.events.first { $0.isDrop }).seconds
            let beats = Float((drop - from) / Self.beat)
            for macroSeed in 1...40 as ClosedRange<UInt32> where !director.macro.gathersIntoDrop {
                var macro = MacroEvents(seed: macroSeed)
                _ = macro.step(
                    MacroEvents.Moment(
                        beatBegan: true, beats: 0, phraseBeats: 16, beatSeconds: Float(Self.beat),
                        trackSeconds: Float(from),
                        outlook: MacroEvents.Outlook(
                            kind: .breakdown, dropBeats: beats, dropSize: 1, eventBeats: beats),
                        beatsSinceBurst: 100, fieldActive: false, isIdle: false, jumped: false,
                        dt: 0.05, phraseDownbeat: true),
                    chance: 1)
                if macro.gathersIntoDrop { director.macro = macro }
            }
            try #require(director.macro.gathersIntoDrop)
            for index in 1...Int((drop - from + 1) * 20) {
                let time = from + Double(index) / 20
                _ = director.step(
                    features: DirectorTests.hard(time), occupancy: nil, dt: 0.05,
                    base: TuningValues.dropMoves, position: time)
            }
            let lets = director.log.lines.contains { $0.contains("let go on the drop") }
            #expect(lets, "\(seed)")
            moves.append(director.dropMoves.last)
        }
        #expect(!moves.contains(.compress), "\(moves)")
    }

    /// Before the deep map, every drop takes over and so gets a move, not the zoom alone over
    /// six seeds; once the deep map says nothing built up to it, it gets none.
    @Test func beforeTheDeepMapEveryDropGetsAMove() {
        func moves(_ map: SongMap) -> [DropMove?] {
            (1...6 as ClosedRange<UInt32>).map { seed in
                var director = DirectorPhraseTests.director(map, seed: seed, at: 9)
                for index in 1...40 {
                    let time = 9 + Double(index) / 20
                    _ = director.step(
                        features: DirectorTests.hard(time), occupancy: nil, dt: 0.05,
                        base: TuningValues.dropMoves, position: time)
                }
                return director.dropMoves.last
            }
        }
        var early = Self.map(before: .intro)
        early.deep = nil
        let before = moves(early)
        #expect(before.allSatisfy { $0 != nil } && Set(before).count > 1, "\(before)")
        #expect(moves(Self.map(before: .intro)).allSatisfy { $0 == nil })
    }

    /// A compression's or a cut's new look keeps the camera out of the flock over twenty
    /// seeds, from a tunnel seen from inside: neither the inside camera nor the tunnel.
    @Test func aDropMovesLookKeepsTheCameraOutside() {
        let inside = Look(
            formation: .tunnel, palette: .director, law: .director, camera: .inside,
            arrangement: .director, orbs: 0)
        for seed in 0..<20 as Range<UInt32> {
            var random = SeededRandom(seed: seed)
            var looks = LookDirector()
            _ = looks.hold(inside, over: 1, random: &random)
            let look = looks.change(
                .burst, traits: .neutral, fixed: nil, over: 1, takeover: false, outside: true,
                random: &random)
            #expect(look.camera != .inside && look.formation != .tunnel, "\(seed): \(look)")
        }
    }
}

extension DirectorDropTests {
    /// The camera's frames round a drop at 10 s whose move is a cut, played from 5 s to 12 s
    /// with `seed` at Camera Cuts `cuts`, 30 a second, and the drop's index among them.
    static func cutDrop(seed: UInt32, cuts: Double = 0.5) throws -> (
        frames: [CameraCuts.Frame], at: Int
    ) {
        let fps = 30.0
        var base = TuningValues.dropMoves
        base[.cameraCuts] = cuts
        var director = DirectorPhraseTests.director(map(before: .breakdown), seed: seed, at: 5)
        director.dropMoves.forced = .cut
        var (frames, at) = ([CameraCuts.Frame](), Int?.none)
        for index in 1...Int(7 * fps) {
            let time = 5 + Double(index) / fps
            let direction = director.step(
                features: DirectorTests.hard(time), occupancy: nil, dt: Float(1 / fps),
                base: base, position: time)
            if at == nil, direction.burst > 0 { at = frames.count }
            frames.append(direction.camera)
        }
        return (frames, try #require(at))
    }

    /// Some of a hard track's drops that cut jump the camera out to far on the drop's frame and
    /// some don't, by the seed; the push before it closes in by over half as much again in the
    /// last bar as in the one before, without a step, and has let go two beats after. At Camera
    /// Cuts 0 the camera does neither. Mutations: `opensFar` always false, or `quickened` 0,
    /// fails.
    @Test func theCameraQuickensIntoADropAndMayOpenOutAtIt() throws {
        let bar = Int(4 * Self.beat * 30)
        var (far, pushed) = ([Bool](), 0)
        for seed in UInt32(1)...8 {
            let (frames, at) = try Self.cutDrop(seed: seed)
            far.append(frames[at].cut && frames[at].distance > 1.5)
            let push = frames[..<at].map(\.push)
            // A figure read whole keeps its distance.
            guard push[at - 1] < 1 else { continue }
            pushed += 1
            let last = push[at - 1 - bar] - push[at - 1]
            let early = push[at - 1 - 2 * bar] - push[at - 1 - bar]
            #expect(early > 0 && last > 1.5 * early, "seed \(seed): \(early), then \(last)")
            let steps = zip(push, push.dropFirst()).map { $0 - $1 }
            #expect(steps.allSatisfy { (0..<0.006) ~= $0 }, "seed \(seed)")
            #expect(frames.last!.push > 0.95, "seed \(seed)")
        }
        #expect(far.contains(true) && far.contains(false) && pushed >= 3, "\(far), \(pushed)")
        let off = try Self.cutDrop(seed: 3, cuts: 0)
        #expect(off.frames.allSatisfy { $0 == CameraCuts.Frame() })
    }

    /// The camera stands far through rule 8's hold after the drop, then glides back once.
    @Test func theFarJumpGlidesBackAfterTheHold() {
        var cuts = CameraCuts(seed: 1)
        cuts.dropJumps = true
        var (tweens, started) = (0, Float?.none)
        for index in 0..<(30 * 12) {
            let beats = Float(index) / 15
            let running = cuts.isTweening
            let frame = cuts.step(
                dt: 1 / 30,
                moment: CameraCuts.Moment(
                    burst: index == 0, beatsSinceBurst: beats, hardness: 0.9, calm: 0.1,
                    formation: .shells, pace: 3),
                rate: 1)
            #expect(frame.cut == (index == 0))
            if cuts.isTweening, !running { (tweens, started) = (tweens + 1, started ?? beats) }
            if beats < 8 { #expect(cuts.cutDistance == CameraShot.Size.far.distance) }
        }
        #expect(tweens == 1 && abs((started ?? 0) - 8) < 0.1, "\(tweens), \((started ?? 0))")
        #expect(abs(cuts.cutDistance - 1) < 1e-4, "\(cuts.cutDistance)")
    }
}
