import Foundation
import TestSupport
import Testing
import simd

@testable import Analysis
@testable import Choreography

/// The field takeovers of medium and fast music and their beat-locked excitement (ADR 0257).
@Suite(.largeStack) struct FieldTakeoverTests {
    static let dt: Float = 1 / 60
    static let beat: Float = 60.0 / 138

    /// Runs `takeover` over `beats` beats of music that isn't calm, returning each beat's frame.
    static func run(
        _ takeover: inout FieldTakeover, beats: Int, calm: Float = 0.05, drive: Float = 0.8,
        kicked: Bool = true, chance: Float = 1, excitement: Float = 1, from first: Int = 0,
        hardForm: Bool = false, blocked: (Int) -> Bool = { _ in false }
    ) -> [(beat: Int, frame: FieldTakeover.Frame, note: String?)] {
        var out: [(Int, FieldTakeover.Frame, String?)] = []
        let steps = Int(beat / dt)
        for count in first..<(first + beats) {
            for step in 0..<steps {
                let result = takeover.step(
                    FieldTakeover.Moment(
                        beatBegan: step == 0, beats: count, phraseBeats: 16, beatSeconds: beat,
                        kicked: kicked, calm: calm, drive: drive, hardness: 0.7, isIdle: false,
                        blocked: blocked(count), dt: dt, hardForm: hardForm),
                    chance: chance, excitement: excitement)
                if step == 0 || step == steps - 1 || result.note != nil {
                    out.append((count, result.frame, result.note))
                }
            }
        }
        return out
    }

    /// A takeover starts only on a phrase's downbeat, lasts a whole number of phrases, and the
    /// weight comes in and goes out smoothly.
    @Test func aTakeoverStartsAndEndsOnPhraseDownbeats() {
        var takeover = FieldTakeover(seed: 5)
        let run = Self.run(&takeover, beats: 16 * 60)
        let starts = run.filter { $0.note?.hasPrefix("field takeover:") == true }
        let ends = run.filter { $0.note == "field takeover ends" }
        #expect(starts.count >= 3, "\(starts.count) takeovers in 60 phrases")
        #expect(starts.allSatisfy { $0.beat % 16 == 0 } && ends.allSatisfy { $0.beat % 16 == 0 })
        let weights = run.map(\.frame.weight)
        #expect(weights.max()! > 0.95 && weights.min()! == 0)
        #expect(zip(weights, weights.dropFirst()).allSatisfy { abs($1 - $0) < 0.6 })
        for (start, end) in zip(starts, ends) {
            let phrases = (end.beat - start.beat) / 16
            #expect((1...3).contains(phrases), "\(phrases) phrases")
        }
        // They rest between: no start within two phrases of an end.
        for end in ends {
            #expect(!starts.contains { $0.beat > end.beat && $0.beat - end.beat <= 16 * 2 })
        }
    }

    /// Round a hard form a takeover runs past three phrases on some seeds and never past six,
    /// and the next may come a phrase sooner; with another form none runs past three.
    @Test func aTakeoverRoundAHardFormRunsLonger() {
        func runs(hardForm: Bool) -> (phrases: [Int], rests: [Int]) {
            var (phrases, rests) = ([Int](), [Int]())
            for seed in UInt32(1)...12 {
                var takeover = FieldTakeover(seed: seed)
                var (start, end): (Int?, Int?) = (nil, nil)
                for entry in Self.run(&takeover, beats: 16 * 60, hardForm: hardForm) {
                    if entry.note?.hasPrefix("field takeover:") == true {
                        if let end { rests.append((entry.beat - end) / 16) }
                        start = entry.beat
                    } else if entry.note != nil, let began = start {
                        phrases.append((entry.beat - began) / 16)
                        (start, end) = (nil, entry.beat)
                    }
                }
            }
            return (phrases, rests)
        }
        let (hard, other) = (runs(hardForm: true), runs(hardForm: false))
        #expect(hard.phrases.contains { $0 > 3 } && hard.phrases.max()! == 6, "\(hard)")
        #expect(other.phrases.max()! == 3, "\(other)")
        #expect(hard.rests.min()! == 2 && other.rests.min()! == 3, "\(hard) \(other)")
    }

    /// The director gives the field that time on a hard form of a hard track, and never on a
    /// calm track, on another form or with Praised Leanings off.
    @Test func onlyAHardFormInMusicThatIsntCalmLeans() {
        func leans(_ formation: Formation, praised: Bool = true, calm: Bool = false) -> Bool {
            var base = TuningValues()
            base[.formation] = Double(Formation.allCases.firstIndex(of: formation)!)
            base[.praisedLeanings] = praised ? 1 : 0
            var director = Director(seed: 5)
            director.startTrack(
                VisualizedTrack(title: "t", artist: nil, genre: calm ? "Ambient" : "Techno"))
            for index in 0..<(4 * 60) {
                _ = director.step(
                    features: DirectorTests.hard(Double(index) / 60), occupancy: nil, dt: Self.dt,
                    base: base)
            }
            return director.leansHard(base)
        }
        #expect(leans(.columns))
        #expect(!leans(.sphere) && !leans(.columns, praised: false))
        #expect(!leans(.columns, calm: true))
    }

    /// A parting shock comes on a kick or a bar's downbeat, not on every beat.
    @Test func aPartingShockComesOnAKick() {
        func parts(kicked: Bool) -> [Int] {
            var takeover = FieldTakeover(seed: 5)
            var inside = 0
            var beats: [Int] = []
            for _ in 0..<40 {
                let run = Self.run(&takeover, beats: 16, kicked: kicked)
                for entry in run where entry.frame.weight > 0.9 && entry.frame.part > 0 {
                    beats.append(entry.beat)
                }
                inside += run.filter { $0.frame.weight > 0.9 }.count
            }
            #expect(inside > 0, "no takeover")
            return Set(beats).sorted()
        }
        #expect(parts(kicked: true).contains { $0 % Director.barBeats != 0 })
        let accents = parts(kicked: false)
        #expect(accents.allSatisfy { $0 % Director.barBeats == 0 })
        #expect(accents.contains { $0 % 16 != 0 }, "no bar's downbeat inside a phrase parts it")
    }

    /// Runs `takeover` phrase by phrase from beat `from` until a field is fully in, returning
    /// the beat after it.
    static func bringIn(_ takeover: inout FieldTakeover, from first: Int) -> Int {
        var beat = first
        while takeover.frame.weight < 0.95 && beat < first + 16 * 200 {
            _ = run(&takeover, beats: 16, from: beat)
            beat += 16
        }
        return beat
    }

    /// A seek back with the map puts the beat count before the takeover's start: the field
    /// goes out over its beats instead of holding until the count comes round again, and so
    /// does it on a seek the director reports.
    @Test func aSeekBackEndsATakeover() {
        var takeover = FieldTakeover(seed: 5)
        let now = Self.bringIn(&takeover, from: 800)
        #expect(takeover.frame.weight > 0.9, "never came in")
        let back = Self.run(&takeover, beats: 6, from: now - 500)
        #expect(back.last!.frame.weight < 0.3, "the field held at \(back.last!.frame.weight)")
        #expect(
            zip(back, back.dropFirst()).allSatisfy { abs($1.frame.weight - $0.frame.weight) < 0.3 })
        var sought = FieldTakeover(seed: 5)
        let at = Self.bringIn(&sought, from: 0)
        sought.sought()
        let after = Self.run(&sought, beats: 6, from: at + 3)
        #expect(after.last!.frame.weight < 0.3 && after.first!.frame.weight > 0.8)
    }

    /// A takeover a phrase's roll won while the cadence held it: the first seed whose roll at
    /// beat 0 wins while blocked, and the run as it stands then.
    static func heldAtTheDownbeat() -> FieldTakeover? {
        for seed in UInt32(0)..<200 {
            var takeover = FieldTakeover(seed: seed)
            _ = run(&takeover, beats: 1, blocked: { _ in true })
            var free = takeover
            let after = run(&free, beats: 15, from: 1)
            if after.contains(where: { $0.note?.hasPrefix("field takeover:") == true }) {
                return takeover
            }
        }
        return nil
    }

    /// A seek drops a takeover the cadence held: the music it was won for has gone.
    @Test func aSeekDropsAHeldTakeover() throws {
        var takeover = try #require(Self.heldAtTheDownbeat(), "no seed held one")
        takeover.sought()
        let after = Self.run(&takeover, beats: 15, from: 1)
        #expect(after.allSatisfy { $0.note == nil && $0.frame.weight == 0 })
    }

    /// A held takeover doesn't start once the music has turned calm before its bar comes.
    @Test func aHeldTakeoverWaitsForMusicThatIsntCalm() throws {
        var takeover = try #require(Self.heldAtTheDownbeat(), "no seed held one")
        let calm = Self.run(&takeover, beats: 15, calm: 0.9, from: 1)
        #expect(calm.allSatisfy { $0.note == nil && $0.frame.weight == 0 })
    }

    /// Rule 8: no takeover starts while the director's burst, comet or a gathering blocks it,
    /// and a takeover in progress parts the field on kicks but doesn't shake it on its bars.
    @Test func aBlockedStepStartsNoTakeoverAndNoShake() {
        var blocked = FieldTakeover(seed: 5)
        let run = Self.run(&blocked, beats: 16 * 60, blocked: { _ in true })
        #expect(run.allSatisfy { $0.frame.weight == 0 && $0.note == nil })
        var takeover = FieldTakeover(seed: 5)
        let now = Self.bringIn(&takeover, from: 0)
        let inside = Self.run(&takeover, beats: 8, from: now - 16 + 1, blocked: { _ in true })
        #expect(inside.contains { $0.frame.part > 0 })
        #expect(inside.allSatisfy { $0.frame.shake == 0 })
        // A phrase's takeover held at its downbeat starts on the first bar the hold lets it,
        // so the takeovers keep their rate.
        var late = FieldTakeover(seed: 5)
        let held = Self.run(&late, beats: 16 * 60, blocked: { $0 % 16 < 6 })
        let starts = held.filter { $0.note?.hasPrefix("field takeover:") == true }
        var free = FieldTakeover(seed: 5)
        let unheld = Self.run(&free, beats: 16 * 60).filter {
            $0.note?.hasPrefix("field takeover:") == true
        }
        #expect(!starts.isEmpty && starts.allSatisfy { $0.beat % 16 == 8 })
        #expect(starts.count >= unheld.count * 3 / 4, "\(starts.count) of \(unheld.count)")
    }

    /// The director starts no takeover and shakes no field on a burst or comet or within
    /// `CameraCuts.afterBurstBeats` of a burst (rule 8), as a camera cut doesn't.
    @Test func theDirectorsTakeoversKeepTheEventCadence() {
        // With a new form at every section (ADR 0645): a form kept lets one of the hits that shake the
        // field whatever else plays (`Impacts.struck`) land on a comet at this seed.
        let frames = DirectorTests.run(
            seconds: 240, base: .everySection, source: DirectorTests.hard)
        var lastBurst: Int?
        var opened = 0
        var shook = 0
        var near = 0
        for frame in frames {
            let event = frame.direction.burst > 0 || frame.direction.comet > 0
            if frame.direction.burst > 0 { lastBurst = frame.beats }
            if frame.direction.field.shake >= FieldTakeover.openSize * 0.99 { opened += 1 }
            guard frame.direction.field.shake > 0 else { continue }
            shook += 1
            if event
                || lastBurst.map({ Float(frame.beats - $0) < CameraCuts.afterBurstBeats })
                    == true
            {
                near += 1
            }
        }
        #expect(opened > 0 && shook > 0, "no takeover to judge")
        #expect(near == 0, "\(near) of \(shook) shakes on or just after a burst")
    }

    /// A change of track eases a field that's in out over its beats, not in one step.
    @Test func aChangeOfTrackEasesAFieldOut() {
        var takeover = FieldTakeover(seed: 5)
        var phrases = 0
        while takeover.frame.weight < 0.95 && phrases < 200 {
            _ = Self.run(&takeover, beats: 16, chance: 1)
            phrases += 1
        }
        #expect(takeover.frame.weight > 0.9, "never came in")
        takeover.reseed(9)
        let moment = FieldTakeover.Moment(
            beatBegan: false, beats: 1, phraseBeats: 16, beatSeconds: Self.beat, kicked: false,
            calm: 0.05,
            drive: 0.8, hardness: 0.7, isIdle: false, blocked: false, dt: Self.dt)
        let first = takeover.step(moment, chance: 1, excitement: 1).frame
        #expect(first.weight > 0.8, "the field was cut to \(first.weight)")
        var frame = first
        for _ in 0..<Int(6 * Self.beat / Self.dt) {
            frame = takeover.step(moment, chance: 1, excitement: 1).frame
        }
        #expect(frame.weight < 0.3 && frame.part == 0)
    }

    /// Calm music, a quiet part and a panel at zero get no takeover; the same seed repeats.
    @Test func calmQuietOrSwitchedOffMusicGetsNone() {
        func peak(calm: Float, drive: Float, chance: Float) -> Float {
            var takeover = FieldTakeover(seed: 5)
            return Self.run(
                &takeover, beats: 16 * 60, calm: calm, drive: drive, chance: chance
            ).map(\.frame.weight).max()!
        }
        #expect(peak(calm: 0.95, drive: 0.8, chance: 1) == 0)
        #expect(peak(calm: 0.05, drive: 0.1, chance: 1) == 0)
        #expect(peak(calm: 0.05, drive: 0.8, chance: 0) == 0)
        var again = FieldTakeover(seed: 5)
        var first = FieldTakeover(seed: 5)
        #expect(
            Self.run(&first, beats: 400).map(\.frame) == Self.run(&again, beats: 400).map(\.frame))
    }

    /// Inside a takeover each beat pulses the cores and parts the particles, each bar shakes
    /// them and the opening is the largest; outside one nothing fires.
    @Test func theBeatExcitesTheField() {
        var takeover = FieldTakeover(seed: 5)
        let run = Self.run(&takeover, beats: 16 * 60)
        let inside = run.filter { $0.frame.weight > 0.9 }
        #expect(inside.contains { $0.frame.part > 0 } && inside.contains { $0.frame.pulse > 0.3 })
        let shakes = inside.filter { $0.frame.shake > 0 }
        #expect(!shakes.isEmpty && shakes.allSatisfy { $0.beat % 4 == 0 })
        let opening = run.filter { $0.note?.hasPrefix("field takeover:") == true }
        #expect(opening.allSatisfy { $0.frame.shake >= FieldTakeover.openSize * 0.99 })
        #expect(
            run.filter { $0.frame.weight == 0 }.allSatisfy {
                $0.frame.part == 0 && $0.frame.shake == 0 && $0.frame.pulse < 0.01
            })
        var still = FieldTakeover(seed: 5)
        let quiet = Self.run(&still, beats: 16 * 60, excitement: 0)
        #expect(quiet.allSatisfy { $0.frame.part == 0 && $0.frame.shake == 0 })
    }

    /// A takeover brings the calm's haze to music that isn't calm: the haze steers, banks
    /// and whitens at full weight, differently for each kind, and not at weight 0.
    @Test func aTakeoverBringsTheHazeToFastMusic() {
        let base = TuningValues()
        func settled(_ kind: FieldTakeover.Kind, weight: Float) -> Ambience.Frame {
            var ambience = Ambience(seed: 4)
            var field = FieldTakeover.Frame()
            field.weight = weight
            field.kind = kind
            var frame = Ambience.Frame()
            for _ in 0..<200 {
                frame = ambience.step(
                    dt: 0.5, calm: 0, topSpeed: 0.5, lit: 0.9, base: base, field: field)
            }
            return frame
        }
        #expect(settled(.haze, weight: 0).steer == 0 && settled(.haze, weight: 0).white == 0)
        let fog = settled(.fog, weight: 1)
        let sand = settled(.sand, weight: 1)
        let cloud = settled(.cloud, weight: 1)
        #expect(fog.steer > 0.5 && fog.bank > 0 && fog.white > 0.4)
        #expect(sand.bank > fog.bank && sand.bankScale > fog.bankScale)
        #expect(cloud.cloud > fog.cloud && fog.white > sand.white)
        #expect(fog.settle > 1.5, "the banks hold the flock")
    }

    /// A parting shock starts at a random place near the center, as a shock at an orb does,
    /// and none starts for size 0.
    @Test func aPartingShockStartsAtARandomPlace() {
        let tuning = TuningValues()
        var events = FlockEvents()
        events.advance(dt: 0, tuning: tuning)
        events.startPart(size: 0)
        #expect(events.shapes.shocks.allSatisfy { $0 == .none })
        for _ in 0..<4 { events.startPart(size: 1) }
        let centers = events.shapes.shocks.filter { $0 != .none }.map(\.center)
        #expect(centers.count == 4 && Set(centers.map(\.x)).count == 4)
        #expect(
            centers.allSatisfy {
                simd_length(SIMD3($0.x, $0.y, $0.z)) <= tuning.float(.eventAim) + 1e-5
            })
    }

    /// The director brings in takeovers on hard music, with excitement on its beats, and none
    /// on calm music or with the panel at zero.
    @Test func theDirectorBringsInTakeoversOnHardMusic() {
        let frames = DirectorTests.run(seconds: 240, source: DirectorTests.hard)
        let inside = frames.filter { $0.direction.field.weight > 0.9 }
        #expect(!inside.isEmpty, "no takeover in 240 s of hard music")
        #expect(frames.contains { $0.direction.field.part > 0 })
        #expect(frames.contains { $0.direction.field.shake > 0 })
        #expect(inside.contains { $0.direction.ambience.steer > 0 })
        var off = TuningValues()
        off[.fieldTakeovers] = 0
        let none = DirectorTests.run(seconds: 240, base: off, source: DirectorTests.hard)
        #expect(none.allSatisfy { $0.direction.field.weight == 0 })
        let calm = DirectorTests.run(seconds: 240, source: DirectorTests.ambient)
        #expect(calm.allSatisfy { $0.direction.field.weight == 0 })
    }
}
