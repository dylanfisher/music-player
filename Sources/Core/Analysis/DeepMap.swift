import Foundation
import StrictKeys

/// What a song's map knows beyond its frames, beats and sections (ADR 0274): the bars and
/// phrases, the tempo over time, the harmony, what repeats, the volume's pulsing, the texture,
/// single moments and the shape of the whole. Each value has a confidence from 0 to 1, and a
/// reader acts only on what is sure. Made after the map's first part (`SongMapBuilder`), from
/// what the same pass over the file collected.
package struct DeepMap: Sendable, Equatable, Codable {
    /// Bars and phrases on the grid at the track's tempo; nil without one.
    package var bars: Bars?
    /// The tempo over the track, each span steady; empty where no window kept a beat.
    package var tempoSpans: [TempoSpan]
    /// The key over the track, each span one key; empty for music with no clear key.
    package var keys: [KeySpan]
    /// How many times a bar the chord changes, and how sure that is.
    package var chordChangesPerBar: Float
    package var chordConfidence: Float
    /// The 12 pitch classes, C first, of each beat of the bars' grid, each 0 to 255 of the
    /// beat's largest; empty without bars.
    package var chroma: Data
    /// The roughness of the notes sounding together, a second at a time, 0 to 255.
    package var dissonance: Data
    /// The sections placed again with the boundaries of what repeats and where the tempo
    /// changes. The map's own sections stay as its first part made them, so the director's
    /// plan doesn't move when the deep map arrives.
    package var sections: [SongSection]
    /// One reading for each of `sections`, in their order.
    package var readings: [SectionReading]
    /// The letter of the refrain, the sections that return most at the highest intensity.
    var refrain: Int?
    var refrainConfidence: Float
    /// Where the level of some bands rises and falls in a steady rhythm.
    package var pulses: [Pulse]
    /// How long hits ring on, about the seconds a reverb takes to fall 60 dB, and how sure.
    package var reverbSeconds: Float
    package var reverbConfidence: Float
    /// How much steady noise and crackle between the notes there is, 0 to 1, and how sure.
    var grain: Float
    var grainConfidence: Float
    /// Single moments: a stop, a fill, the largest hit, a key or tempo change, a riser, a bass
    /// return.
    package var moments: [Moment]
    /// The spread of the track's loudness from its quiet tenth to its loudest twentieth, in dB.
    package var loudnessRangeDB: Float
    /// The track's arc, how sure, and the middle of its most intense ten seconds.
    package var arc: Arc
    package var arcConfidence: Float
    package var peakSeconds: Double
    /// The seconds each unit of `surprise` starts at: the bars, or with no bars steady blocks.
    package var units: [Double]
    /// For each unit, how far it is from everything before it, 0 to 255.
    package var surprise: Data
    /// The first and last second, which say whether the track runs into the next.
    var head: Edge
    var tail: Edge
    /// What it reads of each drop of the map's own sections: a fake or not, the build and the
    /// stop before it (`DropReading`), in the sections' order; empty with no grid.
    package var drops: [DropReading]
    /// The acid line's course (ADR 0496): its openness a second, where it is heard, the
    /// track's own range of it and its peak; nil where no line is heard.
    package var acid: Course?
    /// The hats' rate (`AccentFeatures.hatShare`), the kicks', the snares' and the toms' and
    /// claps' hits a bar (over `DrumReading.fullHits`), and the breaks' density
    /// (`BreakDensity`), each a course over the track (ADR 0504); nil where not heard.
    package var hats: Course?
    package var kick: Course?
    package var snare: Course?
    package var tomClap: Course?
    package var breaks: Course?
    /// The mid and the high bands' mean level's own range over the frames that aren't silent
    /// (ADR 0504); nil with none. The low bands' is in the map's frames.
    package var mids: LevelRange?
    package var highs: LevelRange?
    /// The reverb's course over the track (ADR 0506), on `reverbScale`; nil where too few hits
    /// ring alone to read a part.
    var reverb: Course?
    /// The melody's register, the bass's pitch and how far the filter sweeps, each on the
    /// scale `NoteCourses` gives it (ADR 0507); nil where the tracker is never sure for long.
    package var register: Course?
    package var bassPitch: Course?
    package var sweep: Course?
    /// How distorted the sound is (`DistortionReader`, ADR 0512); nil where all is silent.
    package var distortion: Course?
    /// How far one melodic line leads (`LeadLine`, ADR 0557), present where it does for whole
    /// phrases; nil where none does.
    package var lead: Course?
    /// How strongly each bar repeats the ones before it (`LoopFinder`, ADR 0627); nil without bars.
    package var loops: Loops?
    /// Each drum hit the pass heard, and each of the loops' bars' bass and melody (ADR 0632); nil
    /// where no drum was heard, and without bars.
    package var hits: Hits?
    package var figures: Figures?

    /// Every course the map has.
    private var courses: [Course] {
        [
            acid, hats, kick, snare, tomClap, breaks, reverb, register, bassPitch, sweep,
            distortion, lead,
        ].compactMap { $0 }
    }

    package enum Arc: String, Sendable, Codable, CaseIterable {
        /// Rising to its peak in the last third.
        case ramp
        /// Rising to a peak in the middle and falling after.
        case arch
        /// Three or more steps of level.
        case terraces
        /// One level throughout, with a beat or hits.
        case plateau
        /// One level throughout with few hits, a held sound.
        case drone
        /// None of those, and no section returns.
        case throughComposed
        /// None of those.
        case other
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case bars, tempoSpans, keys, chordChangesPerBar, chordConfidence, chroma, dissonance
        case sections, readings, refrain, refrainConfidence, pulses, reverbSeconds
        case reverbConfidence
        case grain, grainConfidence, moments, loudnessRangeDB, arc, arcConfidence, peakSeconds
        case units, surprise, head, tail
        case drops, acid, hats, kick, snare, tomClap, breaks, mids, highs, reverb
        case register, bassPitch, sweep, distortion, lead, loops, hits, figures
    }

    init(
        bars: Bars?, tempoSpans: [TempoSpan], keys: [KeySpan], chordChangesPerBar: Float,
        chordConfidence: Float, chroma: Data, dissonance: Data, sections: [SongSection],
        readings: [SectionReading], refrain: Int?, refrainConfidence: Float, pulses: [Pulse],
        reverbSeconds: Float,
        reverbConfidence: Float, grain: Float, grainConfidence: Float, moments: [Moment],
        loudnessRangeDB: Float, arc: Arc, arcConfidence: Float, peakSeconds: Double,
        units: [Double], surprise: Data, head: Edge, tail: Edge, drops: [DropReading] = []
    ) {
        precondition(units.count == surprise.count, "a surprise for each unit")
        self.bars = bars
        self.tempoSpans = tempoSpans
        self.keys = keys
        self.chordChangesPerBar = chordChangesPerBar
        self.chordConfidence = chordConfidence
        self.chroma = chroma
        self.dissonance = dissonance
        self.sections = sections
        self.readings = readings
        self.refrain = refrain
        self.refrainConfidence = refrainConfidence
        self.pulses = pulses
        self.reverbSeconds = reverbSeconds
        self.reverbConfidence = reverbConfidence
        self.grain = grain
        self.grainConfidence = grainConfidence
        self.moments = moments
        self.loudnessRangeDB = loudnessRangeDB
        self.arc = arc
        self.arcConfidence = arcConfidence
        self.peakSeconds = peakSeconds
        self.units = units
        self.surprise = surprise
        self.head = head
        self.tail = tail
        self.drops = drops
    }

    package init(from decoder: any Decoder) throws {
        let container = try strictContainer(decoder, CodingKeys.self)
        bars = try container.decodeIfPresent(Bars.self, forKey: .bars)
        tempoSpans = try container.decode([TempoSpan].self, forKey: .tempoSpans)
        keys = try container.decode([KeySpan].self, forKey: .keys)
        chordChangesPerBar = try container.decode(Float.self, forKey: .chordChangesPerBar)
        chordConfidence = try container.decode(Float.self, forKey: .chordConfidence)
        chroma = try container.decode(Data.self, forKey: .chroma)
        dissonance = try container.decode(Data.self, forKey: .dissonance)
        sections = try container.decode([SongSection].self, forKey: .sections)
        readings = try container.decode([SectionReading].self, forKey: .readings)
        refrain = try container.decodeIfPresent(Int.self, forKey: .refrain)
        refrainConfidence = try container.decode(Float.self, forKey: .refrainConfidence)
        pulses = try container.decode([Pulse].self, forKey: .pulses)
        reverbSeconds = try container.decode(Float.self, forKey: .reverbSeconds)
        reverbConfidence = try container.decode(Float.self, forKey: .reverbConfidence)
        grain = try container.decode(Float.self, forKey: .grain)
        grainConfidence = try container.decode(Float.self, forKey: .grainConfidence)
        moments = try container.decode([Moment].self, forKey: .moments)
        loudnessRangeDB = try container.decode(Float.self, forKey: .loudnessRangeDB)
        arc = try container.decode(Arc.self, forKey: .arc)
        arcConfidence = try container.decode(Float.self, forKey: .arcConfidence)
        peakSeconds = try container.decode(Double.self, forKey: .peakSeconds)
        units = try container.decode([Double].self, forKey: .units)
        surprise = try container.decode(Data.self, forKey: .surprise)
        head = try container.decode(Edge.self, forKey: .head)
        tail = try container.decode(Edge.self, forKey: .tail)
        drops = try container.decode([DropReading].self, forKey: .drops)
        acid = try container.decodeIfPresent(Course.self, forKey: .acid)
        hats = try container.decodeIfPresent(Course.self, forKey: .hats)
        kick = try container.decodeIfPresent(Course.self, forKey: .kick)
        snare = try container.decodeIfPresent(Course.self, forKey: .snare)
        tomClap = try container.decodeIfPresent(Course.self, forKey: .tomClap)
        breaks = try container.decodeIfPresent(Course.self, forKey: .breaks)
        mids = try container.decodeIfPresent(LevelRange.self, forKey: .mids)
        highs = try container.decodeIfPresent(LevelRange.self, forKey: .highs)
        reverb = try container.decodeIfPresent(Course.self, forKey: .reverb)
        register = try container.decodeIfPresent(Course.self, forKey: .register)
        bassPitch = try container.decodeIfPresent(Course.self, forKey: .bassPitch)
        sweep = try container.decodeIfPresent(Course.self, forKey: .sweep)
        distortion = try container.decodeIfPresent(Course.self, forKey: .distortion)
        lead = try container.decodeIfPresent(Course.self, forKey: .lead)
        loops = try container.decodeIfPresent(Loops.self, forKey: .loops)
        hits = try container.decodeIfPresent(Hits.self, forKey: .hits)
        figures = try container.decodeIfPresent(Figures.self, forKey: .figures)
        let unit: ClosedRange<Float> = 0...1
        guard chordChangesPerBar.isFinite, chordChangesPerBar >= 0,
            [
                chordConfidence, refrainConfidence, reverbConfidence, grain, grainConfidence,
                arcConfidence,
            ].allSatisfy(unit.contains),
            reverbSeconds.isFinite, reverbSeconds >= 0, loudnessRangeDB.isFinite,
            loudnessRangeDB >= 0, peakSeconds.isFinite, peakSeconds >= 0,
            figures.map({ $0.bars.count == loops?.starts.count }) ?? true,
            chroma.count % 12 == 0, units.count == surprise.count,
            zip(units, units.dropFirst()).allSatisfy({ $0 < $1 }),
            refrain.map({ letter in readings.contains { $0.letter == letter } }) ?? true
        else { throw invalidMap(decoder, "a deep map out of range") }
    }

    /// The deep map's checks against the track's length: sections that cover it in order, a
    /// reading for each, a chroma for each beat of the bars' grid, nothing past the end.
    func fits(durationSeconds: Double) -> Bool {
        sections.first?.startSeconds == 0 && sections.last?.endSeconds == durationSeconds
            && zip(sections, sections.dropFirst()).allSatisfy { $0.endSeconds == $1.startSeconds }
            && readings.count == sections.count
            && chroma.count == (bars?.grid.count ?? 0) * 12
            && (bars.map { $0.grid.seconds(ofBeat: $0.grid.count - 1) <= durationSeconds } ?? true)
            && (units.last ?? 0) <= durationSeconds
            && tempoSpans.allSatisfy { $0.endSeconds <= durationSeconds + 1 }
            && keys.allSatisfy { $0.endSeconds <= durationSeconds + 1 }
            && moments.allSatisfy { $0.seconds <= durationSeconds }
            && pulses.allSatisfy { $0.endSeconds <= durationSeconds + 1 }
            && drops.allSatisfy { $0.seconds <= durationSeconds }
            && courses.allSatisfy { $0.fits(durationSeconds: durationSeconds) }
            && loops?.fits(durationSeconds: durationSeconds) ?? true
            && hits?.fits(durationSeconds: durationSeconds) ?? true
            && bars.map { $0.firstDownbeat < min($0.beatsPerBar, $0.grid.count) } ?? true
    }
}

extension DeepMap {
    /// The reverbs the course's 0 and 1 stand for, in seconds, even by octaves between.
    private static let reverbs: ClosedRange<Float> = 0.15...6

    /// A reverb of `seconds` as its course keeps it, 0 to 1.
    static func reverbScale(_ seconds: Float) -> Float {
        DeepMath.clamp(
            log2(max(seconds, reverbs.lowerBound) / reverbs.lowerBound)
                / log2(reverbs.upperBound / reverbs.lowerBound))
    }

    /// The reverb of the part `position` seconds into the track falls in, nil where its course
    /// has none.
    package func partReverbSeconds(at position: Double) -> Float? {
        guard let reverb, reverb.isPresent(at: position) else { return nil }
        return Self.reverbs.lowerBound
            * pow(Self.reverbs.upperBound / Self.reverbs.lowerBound, reverb.value(at: position))
    }

    /// The bars: the grid at the track's tempo they are on, how many beats each holds, which
    /// beat of the grid is the first downbeat, and the phrase: how many bars, from which bar.
    package struct Bars: Sendable, Equatable, Codable {
        /// The grid at the track's tempo, which can be twice the map's `beats`, the pulse the
        /// director follows: drum and bass has its tempo here and half of it there.
        package var grid: BeatGrid
        package var beatsPerBar: Int
        package var firstDownbeat: Int
        /// How sure the bar's length is: from 0 where another meter's fold spreads the accents
        /// as much, or they barely differ over the bar, to 1 where no other meter's fold
        /// spreads them at all.
        package var meterConfidence: Float
        /// How sure the downbeat is, which of the bar's beats is its first: low on four on the
        /// floor, where beats 1 and 3 sound alike.
        package var downbeatConfidence: Float
        package var phraseBars: Int
        package var phraseFirstBar: Int
        var phraseConfidence: Float
        /// How sure the mids are that the tempo is twice the low band's, from snares between
        /// the kicks, as drum and bass has; from `BeatGrid.doublingConfidence` the grid is
        /// the double.
        package var doubledByMids: Float
        /// How much the snare falls on the bar's third beat, not its second and fourth: a
        /// half-time feel against the tempo, as dubstep and much drum and bass have.
        package var halfTimeFeel: Float

        enum CodingKeys: String, CodingKey, CaseIterable {
            case grid, beatsPerBar, firstDownbeat, meterConfidence, downbeatConfidence
            case phraseBars, phraseFirstBar
            case phraseConfidence, doubledByMids, halfTimeFeel
        }

        init(
            grid: BeatGrid, beatsPerBar: Int, firstDownbeat: Int, meterConfidence: Float,
            downbeatConfidence: Float, phraseBars: Int, phraseFirstBar: Int,
            phraseConfidence: Float, doubledByMids: Float,
            halfTimeFeel: Float
        ) {
            self.grid = grid
            self.beatsPerBar = beatsPerBar
            self.firstDownbeat = firstDownbeat
            self.meterConfidence = meterConfidence
            self.downbeatConfidence = downbeatConfidence
            self.phraseBars = phraseBars
            self.phraseFirstBar = phraseFirstBar
            self.phraseConfidence = phraseConfidence
            self.doubledByMids = doubledByMids
            self.halfTimeFeel = halfTimeFeel
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            grid = try container.decode(BeatGrid.self, forKey: .grid)
            beatsPerBar = try container.decode(Int.self, forKey: .beatsPerBar)
            firstDownbeat = try container.decode(Int.self, forKey: .firstDownbeat)
            meterConfidence = try container.decode(Float.self, forKey: .meterConfidence)
            downbeatConfidence = try container.decode(Float.self, forKey: .downbeatConfidence)
            phraseBars = try container.decode(Int.self, forKey: .phraseBars)
            phraseFirstBar = try container.decode(Int.self, forKey: .phraseFirstBar)
            phraseConfidence = try container.decode(Float.self, forKey: .phraseConfidence)
            doubledByMids = try container.decode(Float.self, forKey: .doubledByMids)
            halfTimeFeel = try container.decode(Float.self, forKey: .halfTimeFeel)
            guard [3, 4, 6].contains(beatsPerBar), (0..<beatsPerBar).contains(firstDownbeat),
                [2, 4, 8, 16, 32].contains(phraseBars), (0..<phraseBars).contains(phraseFirstBar),
                [
                    meterConfidence, downbeatConfidence, phraseConfidence, doubledByMids,
                    halfTimeFeel,
                ].allSatisfy({
                    (0...1).contains($0)
                })
            else { throw invalidMap(decoder, "bars out of range") }
        }

        /// The grid's beat index of the downbeat of bar `bar`, counting from the first.
        package func beat(ofBar bar: Int) -> Int { firstDownbeat + bar * beatsPerBar }
    }

    /// A stretch whose tempo holds.
    package struct TempoSpan: Sendable, Equatable, Codable {
        package var startSeconds: Double
        package var endSeconds: Double
        package var bpm: Double
        package var confidence: Float

        enum CodingKeys: String, CodingKey, CaseIterable {
            case startSeconds, endSeconds, bpm, confidence
        }

        init(startSeconds: Double, endSeconds: Double, bpm: Double, confidence: Float) {
            self.startSeconds = startSeconds
            self.endSeconds = endSeconds
            self.bpm = bpm
            self.confidence = confidence
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            startSeconds = try container.decode(Double.self, forKey: .startSeconds)
            endSeconds = try container.decode(Double.self, forKey: .endSeconds)
            bpm = try container.decode(Double.self, forKey: .bpm)
            confidence = try container.decode(Float.self, forKey: .confidence)
            guard startSeconds.isFinite, startSeconds >= 0, endSeconds > startSeconds,
                endSeconds.isFinite, (35...360).contains(bpm), (0...1).contains(confidence)
            else { throw invalidMap(decoder, "a tempo span out of range") }
        }
    }

    /// A stretch in one key: its tonic, a pitch class with C at 0, and its mode.
    package struct KeySpan: Sendable, Equatable, Codable {
        package var startSeconds: Double
        package var endSeconds: Double
        package var tonic: Int
        package var minor: Bool
        package var confidence: Float

        enum CodingKeys: String, CodingKey, CaseIterable {
            case startSeconds, endSeconds, tonic, minor, confidence
        }

        init(startSeconds: Double, endSeconds: Double, tonic: Int, minor: Bool, confidence: Float) {
            self.startSeconds = startSeconds
            self.endSeconds = endSeconds
            self.tonic = tonic
            self.minor = minor
            self.confidence = confidence
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            startSeconds = try container.decode(Double.self, forKey: .startSeconds)
            endSeconds = try container.decode(Double.self, forKey: .endSeconds)
            tonic = try container.decode(Int.self, forKey: .tonic)
            minor = try container.decode(Bool.self, forKey: .minor)
            confidence = try container.decode(Float.self, forKey: .confidence)
            guard startSeconds.isFinite, startSeconds >= 0, endSeconds > startSeconds,
                endSeconds.isFinite, (0..<12).contains(tonic), (0...1).contains(confidence)
            else { throw invalidMap(decoder, "a key span out of range") }
        }
    }

    /// What the deep map reads of one section: its letter (sections with one letter are one
    /// part returning, a prime one changed), the rhythm under it, and for a drop how likely it
    /// is a fake, one that falls back to the build within a few bars.
    package struct SectionReading: Sendable, Equatable, Codable {
        package var letter: Int
        package var prime: Bool
        package var letterConfidence: Float
        package var rhythm: Rhythm
        /// How far a straight beat is pushed toward triplets, 0 straight to 1, and how sure.
        package var swing: Float
        package var rhythmConfidence: Float
        var fakeDrop: Float?

        package enum Rhythm: String, Sendable, Codable, CaseIterable {
            /// A kick on every beat.
            case fourOnTheFloor
            /// The snare on the third beat of the bar only.
            case halfTime
            /// Played drums, or chopped ones: ghost notes, snares off the backbeat, most 16ths hit.
            case breakbeat
            /// A kick that skips beats 2 and 4 over swung hats.
            case twoStep
            /// The bar split 3+3+2, as tresillo and dembow are.
            case tresillo
            /// A steady programmed beat that is none of the above.
            case straight
            /// No beat.
            case noPulse
        }

        enum CodingKeys: String, CodingKey, CaseIterable {
            case letter, prime, letterConfidence, rhythm, swing, rhythmConfidence, fakeDrop
        }

        init(
            letter: Int, prime: Bool, letterConfidence: Float, rhythm: Rhythm, swing: Float,
            rhythmConfidence: Float, fakeDrop: Float?
        ) {
            self.letter = letter
            self.prime = prime
            self.letterConfidence = letterConfidence
            self.rhythm = rhythm
            self.swing = swing
            self.rhythmConfidence = rhythmConfidence
            self.fakeDrop = fakeDrop
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            letter = try container.decode(Int.self, forKey: .letter)
            prime = try container.decode(Bool.self, forKey: .prime)
            letterConfidence = try container.decode(Float.self, forKey: .letterConfidence)
            rhythm = try container.decode(Rhythm.self, forKey: .rhythm)
            swing = try container.decode(Float.self, forKey: .swing)
            rhythmConfidence = try container.decode(Float.self, forKey: .rhythmConfidence)
            fakeDrop = try container.decodeIfPresent(Float.self, forKey: .fakeDrop)
            guard letter >= 0,
                [letterConfidence, swing, rhythmConfidence, fakeDrop ?? 0]
                    .allSatisfy({ (0...1).contains($0) })
            else { throw invalidMap(decoder, "a section reading out of range") }
        }
    }

    /// The level of some bands rising and falling in a steady rhythm over a stretch.
    package struct Pulse: Sendable, Equatable, Codable {
        package var startSeconds: Double
        package var endSeconds: Double
        package var kind: Kind
        /// The band groups that pulse, a bit each: sub and bass, low mids, mids, highs.
        package var groups: Int
        /// How far the level falls from its top to its bottom, in dB.
        package var depthDB: Float
        /// The pulse's period in beats, for a pulse locked to the beat; nil for one that isn't.
        package var periodBeats: Double?
        package var rateHz: Double
        package var confidence: Float

        package enum Kind: String, Sendable, Codable, CaseIterable {
            /// Ducking under each kick and recovering through the beat.
            case sidechain
            /// Chopped on and off on the 8ths or 16ths.
            case gate
            /// One band's steady wobble, out of time with the beat.
            case tremolo
            /// The low band's wobble locked to the tempo.
            case wobble
            /// The low band beating a few times a second out of time with the beat, as detuned
            /// saws do in a Reese bass.
            case beating
        }

        /// The band groups, as `LiveAnalyzer`'s bands: sub and bass, low mids, mids, highs.
        static let groupBands = [0..<5, 5..<8, 8..<11, 11..<16]

        enum CodingKeys: String, CodingKey, CaseIterable {
            case startSeconds, endSeconds, kind, groups, depthDB, periodBeats, rateHz, confidence
        }

        init(
            startSeconds: Double, endSeconds: Double, kind: Kind, groups: Int, depthDB: Float,
            periodBeats: Double?, rateHz: Double, confidence: Float
        ) {
            self.startSeconds = startSeconds
            self.endSeconds = endSeconds
            self.kind = kind
            self.groups = groups
            self.depthDB = depthDB
            self.periodBeats = periodBeats
            self.rateHz = rateHz
            self.confidence = confidence
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            startSeconds = try container.decode(Double.self, forKey: .startSeconds)
            endSeconds = try container.decode(Double.self, forKey: .endSeconds)
            kind = try container.decode(Kind.self, forKey: .kind)
            groups = try container.decode(Int.self, forKey: .groups)
            depthDB = try container.decode(Float.self, forKey: .depthDB)
            periodBeats = try container.decodeIfPresent(Double.self, forKey: .periodBeats)
            rateHz = try container.decode(Double.self, forKey: .rateHz)
            confidence = try container.decode(Float.self, forKey: .confidence)
            guard startSeconds.isFinite, startSeconds >= 0, endSeconds > startSeconds,
                endSeconds.isFinite, (1..<16).contains(groups), depthDB.isFinite, depthDB >= 0,
                periodBeats.map({ $0 > 0 && $0.isFinite }) ?? true, rateHz.isFinite, rateHz > 0,
                (0...1).contains(confidence)
            else { throw invalidMap(decoder, "a pulse out of range") }
        }
    }

    /// One moment of the track, or a short stretch of it.
    package struct Moment: Sendable, Equatable, Codable {
        /// The seconds a track opens over: no hit in them is its hardest, and none gets an impact.
        package static let opening = 10.0

        package var kind: Kind
        package var seconds: Double
        package var endSeconds: Double?
        package var confidence: Float

        package enum Kind: String, Sendable, Codable, CaseIterable {
            /// The music stops for a moment and starts again.
            case stop
            /// A burst of hits in the last bar of a phrase.
            case fill
            /// The hardest hit of the track past its opening.
            case largestHit
            /// The quietest point within the music.
            case quietest
            case keyChange
            case tempoChange
            /// Where the track's closing fade begins.
            case fadeStart
            /// The last chord, left to ring out.
            case lastChord
            /// The brightness or a noise band climbing over seconds.
            case riser
            /// The gaps between hits halving.
            case roll
            /// The low bands emptying while the rest holds.
            case filterSweep
            /// A jump into full energy that falls back within a few bars.
            case fakeDrop
            /// The bass and the beat coming back after seconds of a thinned-out low end, with
            /// no drop there (`BassReturns`).
            case bassReturn
        }

        enum CodingKeys: String, CodingKey, CaseIterable {
            case kind, seconds, endSeconds, confidence
        }

        init(kind: Kind, seconds: Double, endSeconds: Double? = nil, confidence: Float) {
            self.kind = kind
            self.seconds = seconds
            self.endSeconds = endSeconds
            self.confidence = confidence
        }

        package init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            kind = try container.decode(Kind.self, forKey: .kind)
            seconds = try container.decode(Double.self, forKey: .seconds)
            endSeconds = try container.decodeIfPresent(Double.self, forKey: .endSeconds)
            confidence = try container.decode(Float.self, forKey: .confidence)
            guard seconds.isFinite, seconds >= 0, endSeconds.map({ $0 > seconds }) ?? true,
                (0...1).contains(confidence)
            else { throw invalidMap(decoder, "a moment out of range") }
        }
    }

    /// A track's first or last second: its level and 16 bands, on the live analysis's scale,
    /// and whether it is silent.
    struct Edge: Sendable, Equatable, Codable {
        var level: Float
        var bands: [Float]
        var silent: Bool

        enum CodingKeys: String, CodingKey, CaseIterable {
            case level, bands, silent
        }

        init(level: Float, bands: [Float], silent: Bool) {
            self.level = level
            self.bands = bands
            self.silent = silent
        }

        init(from decoder: any Decoder) throws {
            let container = try strictContainer(decoder, CodingKeys.self)
            level = try container.decode(Float.self, forKey: .level)
            bands = try container.decode([Float].self, forKey: .bands)
            silent = try container.decode(Bool.self, forKey: .silent)
            guard (0...1).contains(level), bands.count == LiveAnalyzer.bandCount,
                bands.allSatisfy({ (0...1).contains($0) })
            else { throw invalidMap(decoder, "an edge out of range") }
        }
    }
}
