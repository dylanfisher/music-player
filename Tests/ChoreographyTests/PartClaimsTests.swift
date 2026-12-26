import Foundation
import Testing

@testable import Analysis
@testable import Choreography

/// How far each part asks to lead (`PartClaims`) and the bass's lead (`BassLead`, ADR 0635), on
/// written maps of bars of 2 s.
@Suite(.largeStack) struct PartClaimsTests {
    typealias Part = PartClaims.Part
    typealias Drum = DeepMap.Hits.Drum

    static let bars = 48
    static let bar = 2.0
    /// A bass line of eight notes a bar, a note held through, and one heard only between the kicks
    /// it doubles.
    static let riff: [Float?] = [
        36, nil, 39, nil, 41, nil, 36, 43, nil, 41, 39, nil, 36, nil, 34, 36,
    ]
    static let held = [Float?](repeating: 33, count: 16)
    static let doubled: [Float?] = (0..<16).map { $0 % 4 == 0 ? nil : 33 }

    /// A map of `bars` with the layers' strengths, 0 to 1, `voice` by the second, the figure each
    /// bar plays by `bass`, and a kick on each beat with a snare on two of them.
    static func map(
        bass: Float = 0.6, drums: Float = 0.6, voice: (Int) -> Float = { _ in 0 },
        sections: [Double] = [0], layered: Bool = true, figure: (Int) -> [Float?]
    ) -> SongMap {
        let duration = Double(bars) * bar
        var map = SongFollowerTests.deepened(
            SongPlanTests.map(
                duration: duration,
                sections.map { SongPlanTests.Part(start: $0, kind: .main, intensity: 0.9) }))
        map.deep?.loops = DeepMap.Loops(
            starts: (0..<bars).map { Double($0) * bar }, endSeconds: duration,
            alike: Data(count: 4 * bars))
        map.deep?.figures = DeepMap.Figures(
            (0..<bars).map {
                DeepMap.Figures.Bar(
                    bass: figure($0), melody: [Float?](repeating: nil, count: 16))
            })
        map.deep?.hits = DeepMap.Hits(
            (0..<4 * bars).map { beat in
                DeepMap.Hits.Hit(
                    seconds: Double(beat) * bar / 4, drum: beat % 4 == 3 ? .snare : .kick,
                    strength: 1, confidence: 1)
            })
        func layer(_ strength: (Int) -> Float) -> SoundLayers.Layer {
            SoundLayers.Layer(
                reader: .musicUnderstanding,
                strength: Data((0..<Int(duration)).map { UInt8(255 * strength($0)) }),
                present: [SoundLayers.Stretch(startSeconds: 0, endSeconds: duration)])
        }
        map.layers = SoundLayers(
            voice: layer(voice), drums: layered ? layer { _ in drums } : nil,
            bass: layered ? layer { _ in bass } : nil)
        return map
    }

    static func claims(_ map: SongMap) throws -> PartClaims { try #require(PartClaims(map: map)) }

    /// The bass's claim halfway in, and its share of the bars led.
    static func bass(_ map: SongMap) throws -> (claim: Float, led: Float) {
        let claims = try claims(map)
        let led = claims.leads.filter { $0 == .bass }.count
        return (claims.claims[bars / 2][Part.bass.rawValue], Float(led) / Float(bars))
    }

    @Test func aMovingRiffClaimsMuchAndAHeldSubLittle() throws {
        let riff = try Self.bass(Self.map { _ in Self.riff })
        let held = try Self.bass(Self.map(bass: 1) { _ in Self.held })
        let doubled = try Self.bass(Self.map { _ in Self.doubled })
        #expect(riff.claim > 0.5 && riff.led == 1, "\(riff)")
        #expect(held.claim < 0.05 && held.led == 0, "\(held)")
        #expect(doubled.claim < 0.05 && doubled.led == 0, "\(doubled)")
        // Below macOS 27 its figure and the low bands stand in for its layer, trusted less.
        #expect(try Self.bass(Self.map(layered: false) { _ in Self.riff }).led == 1)
        let sung = try [true, false].map { layered in
            try Self.bass(
                Self.map(bass: 0.8, voice: { _ in 0.8 }, layered: layered) { _ in Self.riff })
        }
        #expect(sung[1].claim > 0.2 && sung[1].claim < 0.9 * sung[0].claim, "\(sung)")
    }

    /// Something new claims more than what has gone round for long.
    @Test func aNewFigureClaimsMoreThanAnOldOne() throws {
        let other: [Float?] = Self.riff.map { $0.map { $0 + 5 } }
        let claims = try Self.claims(Self.map { $0 < 24 ? Self.riff : other }).claims
        let bass = Part.bass.rawValue
        #expect(claims[25][bass] > 1.3 * claims[22][bass])
        #expect(claims[47][bass] < 1.1 * claims[22][bass])
    }

    /// A voice as strong as the bass takes the lead from it where it comes in, and gives it back once
    /// it is gone, and one in snatches leaves the leads long.
    @Test func aVoiceLevelWithTheBassLeads() throws {
        let sung = try Self.claims(
            Self.map(voice: { 32..<64 ~= $0 ? 0.6 : 0 }) { _ in Self.riff })
        #expect(sung.leads[0..<15].allSatisfy { $0 == .bass })
        #expect(sung.leads[18..<31].allSatisfy { $0 == .voice }, "\(sung.leads)")
        #expect(sung.leads[34...].allSatisfy { $0 == .bass })
        let snatched = try Self.claims(
            Self.map(voice: { $0 % 6 < 3 ? 0.6 : 0.2 }) { _ in Self.riff })
        var held = 1
        for (before, now) in zip(snatched.leads, snatched.leads.dropFirst()) {
            #expect(now == before || held >= PartClaims.leastBars)
            held = now == before ? held + 1 : 1
        }
    }

    /// Two parts that trade a few hundredths each bar don't trade the lead.
    @Test func twoCloseClaimsDontFlicker() {
        let claims = (0..<40).map { bar -> [Float] in
            var claims = [Float](repeating: 0, count: Part.count)
            claims[Part.bass.rawValue] = bar % 2 == 0 ? 0.55 : 0.5
            claims[Part.drums.rawValue] = bar % 2 == 0 ? 0.5 : 0.55
            return claims
        }
        let leads = PartClaims.leads(claims, opens: (0..<40).map { $0 == 0 })
        #expect(leads.allSatisfy { $0 == .bass })
    }

    /// The director over `map` for `seconds`, a drum on each beat and the riff's pitch heard, under
    /// Bass Lead `lever`.
    static func direct(
        _ map: SongMap?, lever: Double, seconds: Double = 24
    ) -> (directions: [Direction], director: Director) {
        var director = Director()
        director.startTrack(nil, seed: 3)
        if let map { director.useMap(map) }
        var base = TuningValues()
        base[.bassLead] = lever
        let frames = (0..<Int(seconds * 60)).map { frame -> Direction in
            let at = Double(frame) / 60
            var features = BassNotesTests.music(at)
            let step = Int(at.truncatingRemainder(dividingBy: bar) / bar * 16)
            features.sweep.bassHz = riff[step].map { 440 * pow(2, ($0 - 69) / 12) } ?? 0
            return director.step(
                features: features, occupancy: nil, dt: 1.0 / 60, base: base,
                position: map == nil ? nil : at)
        }
        return (frames, director)
    }

    /// A bass that leads has the budget's lead, the shape and the place, never the hue, and the
    /// kick keeps its floor.
    @Test func theBassTakesTheShapeAndThePlaceAndTheKickKeepsItsFloor() {
        let map = Self.map { _ in Self.riff }
        let (_, director) = Self.direct(map, lever: 1)
        #expect(director.leadVoice.lead(of: .shape) == .bass)
        #expect(director.leadVoice.lead(of: .place) == .bass)
        #expect(director.leadVoice.lead(of: .hue) != .bass)
        #expect(director.answerBudget.lead == .bass && director.answerBudget.share(.bass) > 0.95)
        #expect(
            director.answerBudget.share(.kick)
                >= DrumPresence.budgetShare * director.heardKick.presence.heard - 0.01)
        // With no pitch to follow it moves its mass alone.
        let mumbled = Self.map { _ in [Float?](repeating: nil, count: 16) }
        #expect(Self.direct(mumbled, lever: 1).director.bassLead.pitched == 0)
    }

    /// At Bass Lead 0 a bass that would lead changes nothing: the run is the one of a map that says
    /// nothing of what the parts play.
    @Test func atZeroTheRunIsAsBefore() {
        let map = Self.map { _ in Self.riff }
        var untold = map
        untold.deep?.figures = nil
        func text(_ map: SongMap, _ lever: Double) -> [String] {
            Self.direct(map, lever: lever).directions.map { "\($0)" }
        }
        let off = text(map, 0)
        #expect(off == text(untold, 0))
        #expect(off != text(map, 1))
    }
}
