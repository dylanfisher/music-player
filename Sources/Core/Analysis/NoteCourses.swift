import Foundation

/// What the map's pass keeps of the melody's and the sweep's trackers for their courses (ADR
/// 0507): the melody's register, the bass's pitch and how far the filter sweeps, each a mean a
/// second over the readings that are sure; where one line leads (`LeadLine`, ADR 0557); and the
/// same sure pitches for the bars' figures (ADR 0632). A second with too few is absent, since a
/// wrong pitch is worse than none.
package struct NoteCourses {
    /// The keys the register's 0 and 1 stand for: the five octaves the melody is read over.
    package static let keys = MelodyTracker.lowestKey...(MelodyTracker.lowestKey + 60)
    /// The octaves of a sweep's extent its course's 1 stands for.
    package static let fullSweepOctaves: Float = 3
    /// The confidence from which a hop's melody is sure, as a voice must have to lead.
    static let sureMelody: Float = TrackerRun.leading
    /// The confidence from which a hop sweeps: half the most the tracker gives.
    static let sureSweep: Float = 0.5 * SweepReading.trust
    /// How far the bass's pitch may move from one reading to the next and be sure, in octaves:
    /// half a semitone. A pitch found in noise or between two notes moves further.
    static let steadyOctaves: Float = 1.0 / 24
    /// The share of a second's readings that must be sure for it to be heard. A melody has
    /// rests and onsets, which are never sure.
    static let leastMelody: Float = 0.25
    static let leastBass: Float = 0.4
    static let leastSweep: Float = 0.5

    /// One reading's means a second and the share of each second's readings that were sure.
    private struct Sure {
        var values = CourseCollector.Means()
        var share = CourseCollector.Means()

        mutating func add(_ value: Float, weight: Float, at seconds: Double) {
            if weight > 0 { values.add(value, at: seconds, weight: weight) }
            share.add(weight > 0 ? 1 : 0, at: seconds)
        }

        func course(least: Float, durationSeconds: Double) -> Course? {
            let count = SoundLayers.secondCount(durationSeconds: durationSeconds)
            let heard = share.means(count).map { $0 >= least }
            var values = values.means(count)
            // A course joins short gaps: a rest in a phrase keeps the pitch before it.
            for second in values.indices.dropFirst() where !heard[second] {
                values[second] = values[second - 1]
            }
            return Course(
                values: values, heard: heard, heldSeconds: CourseCollector.heldSeconds,
                durationSeconds: durationSeconds)
        }
    }

    private var register = Sure()
    private var bass = Sure()
    private var sweep = Sure()
    private var lastBassHz: Float = 0
    private var line = LeadLine()
    private var figures = FigureFinder()

    /// Where `key`, a MIDI number, is on the register's scale, 0 to 1.
    package static func register(ofKey key: Float) -> Float {
        DeepMath.clamp((key - keys.lowerBound) / (keys.upperBound - keys.lowerBound))
    }

    /// Where a bass at `hz` is on the bass's scale, 0 to 1 over the range it is read in.
    static func bass(ofHz hz: Float) -> Float {
        let range = SweepTracker.bassHz
        let low = Float(range.lowerBound)
        return DeepMath.clamp(log2(max(hz, low) / low) / log2(Float(range.upperBound) / low))
    }

    /// The MIDI key of `hz`, a fraction between two.
    static func key(ofHz hz: Float) -> Float { 69 + 12 * log2(hz / 440) }

    /// Hears one reading of the melody and the sweep, whose window's middle is at `seconds`.
    mutating func add(_ melody: MelodyReading, _ swept: SweepReading, at seconds: Double) {
        register.add(
            Self.register(ofKey: melody.key),
            weight: melody.confidence >= Self.sureMelody ? melody.confidence : 0, at: seconds)
        line.add(melody, at: seconds)
        let steady =
            swept.bassHz > 0 && lastBassHz > 0
            && abs(log2(swept.bassHz / lastBassHz)) <= Self.steadyOctaves
        lastBassHz = swept.bassHz
        figures.add(
            bass: steady ? Self.key(ofHz: swept.bassHz) : nil,
            melody: melody.confidence >= Self.sureMelody ? melody.key : nil, at: seconds)
        bass.add(Self.bass(ofHz: swept.bassHz), weight: steady ? 1 : 0, at: seconds)
        sweep.add(
            DeepMath.clamp(swept.extentOctaves / Self.fullSweepOctaves),
            weight: swept.confidence >= Self.sureSweep ? swept.confidence : 0, at: seconds)
    }

    /// Stores each reading's course in `deep`, over a track `durationSeconds` long, and the figure
    /// of each of `bars`, the ones its loops are read on.
    func store(in deep: inout DeepMap, bars: [LoopFinder.Bar], durationSeconds: Double) {
        deep.register = register.course(
            least: Self.leastMelody, durationSeconds: durationSeconds)
        deep.bassPitch = bass.course(least: Self.leastBass, durationSeconds: durationSeconds)
        deep.sweep = sweep.course(least: Self.leastSweep, durationSeconds: durationSeconds)
        deep.lead = line.course(durationSeconds: durationSeconds)
        deep.figures = figures.figures(bars)
    }
}
