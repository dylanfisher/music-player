import Analysis
import Foundation

/// The beat under the music, from the low onsets (ADR 0246): its tempo and where in the beat
/// it is now, counting beats, so the director can count bars, phrases and sections. Values in,
/// values out, with no clock of its own: each step is given the time it covers.
///
/// It locks on a tempo when four intervals between onsets in a row, folded into 70 to 180
/// BPM, agree. Locked, it runs on its own and pulls its phase to each onset that lands near
/// its grid, so a missed kick or a breakdown with no kick at all keeps the count going; four
/// intervals that agree on another tempo relock it, and five of the last eight onsets off the
/// grid unlock it. An interval that is a whole number of beats, or of quarters of one, is on
/// the grid, so onsets on eighths and sixteenths don't unlock it. Unlocked, an onset is a
/// beat unless one began less than the shortest beat ago, and with no onset for a while, or
/// nothing tapped, it runs at 120, where the first onset only sets its phase.
///
/// Real kicks come with a rolling bass between them and land tens of milliseconds off the
/// grid, so consecutive intervals rarely agree (ADR 0248). So the onsets of the last few
/// seconds are kept too, and every pair of them votes: the beat length that explains the
/// most of their intervals, as whole beats or halves, locks the clock when it explains enough,
/// and keeps it locked, whatever single onsets miss. An onset's place in the beat, not the
/// interval since the last one, says whether it's on the grid.
///
/// A slow or sparse low pulse never brings enough onsets into those few seconds. While they are
/// too few for that vote, a sparse vote takes the onsets of a longer time, wants fewer of them
/// and wants each beat length to explain far more, and locks at a lower `confidence`, which the
/// onsets that follow raise or lower.
package struct BeatClock {
    package static let defaultSeconds: Float = 0.5
    /// The tempos it folds an interval into, as beat lengths: 180 down to 70 BPM.
    static let shortestBeat = Float(BeatGrid.shortestBeat)
    static let longestBeat = Float(BeatGrid.longestBeat)
    /// How near, in beats, an onset must land to the beat grid to count as on it.
    static let matchShare = Float(BeatGrid.matchShare)
    /// The same for an interval that is a part of a beat, as a share of the whole beat: under
    /// half the width of a quarter, so the grid's parts don't cover every interval.
    static let partShare = Float(BeatGrid.partShare)
    /// The grid's finest division.
    static let partsPerBeat: Float = 4
    /// How near folded intervals must come to their median to agree on a tempo.
    static let agreeShare: Float = 0.06
    /// How much of each matched interval's error the beat length takes, and of each onset's
    /// phase error the phase.
    static let tempoFollow: Float = 0.25
    static let phaseFollow: Float = 0.5
    /// Past this many beats an interval says nothing about the tempo: a breakdown's end.
    static let longestMatch: Float = 8
    /// Locked, this many beats with no low onset at all unlock it: a breakdown of 32 keeps the
    /// count for its drop, but a passage with no beat doesn't run the old tempo on for good.
    static let silentBeats: Float = 64
    /// Of the last 8 onsets, this many off the beat unlock it.
    static let misfitsToUnlock = 5
    /// How many folded intervals in a row must agree to lock.
    static let agreeing = 4
    /// Unlocked, it counts onsets as beats while the last came this recently.
    static let countingSeconds: Float = 2 * longestBeat
    /// The onsets the pairs come from: those of the last `historySeconds`, at most
    /// `historyCount`, and at least `historyOnsets` of them to judge a tempo.
    static let historySeconds: Float = 6
    static let historyCount = 24
    static let historyOnsets = 10
    /// How far, in seconds, an interval may miss a whole number of beats and still count, as
    /// a share falling off like a bell; a half beat counts half.
    static let jitterSeconds: Float = 0.025
    /// The longest interval of a pair that votes.
    static let longestPair: Float = 4
    /// The share of the pairs a beat length must explain past what onsets at random would,
    /// to lock the clock, and under which, with most onsets off the grid, it lets go.
    static let explained: Float = 0.06
    static let unexplained: Float = 0.02
    /// How many votes in a row, one an onset, must each explain enough and agree within
    /// `agreeShare` to lock: onsets at random win a vote now and then, never the same one.
    static let steadyVotes = 6
    /// Votes are taken at most this often: each tries every beat length against every pair of
    /// onsets, about 30,000 bells, and dense hats would ask for one every few frames.
    static let voteSeconds: Float = 0.15
    /// The sparse vote: the onsets of the last `sparseSeconds`, at least `sparseOnsets` of them
    /// spread over `sparseSpan` seconds, so a dense track's first seconds never take it; and the
    /// share a beat must explain, two votes in a row. Onsets at random leave no beat explaining
    /// that much of their pairs, so the share, not the count, keeps them from locking.
    static let sparseSeconds: Float = 16
    static let sparseOnsets = 8
    static let sparseSpan: Float = 6
    static let sparseExplained: Float = 0.55
    /// The longest beat the sparse vote tries, 57 BPM; one past `longestBeat` counts as its
    /// half. A pulse at 60 explains more as 60 than as 120, where more fits by chance.
    static let sparseLongestBeat: Float = 1.05
    /// The confidence a sparse vote locks at, what an onset on the beat adds to it and one off
    /// the grid takes, and under which it lets go.
    static let sparseConfidence: Float = 0.5
    static let confidenceGained: Float = 0.1
    static let confidenceLost: Float = 0.15
    static let leastConfidence: Float = 0.25
    /// The beat lengths tried, in steps of this share, then refined around the best.
    static let tryStep: Float = 0.01
    /// The tempo the votes lean to when two in range explain as much, as a bell over octaves:
    /// a beat and its double explain the same intervals.
    static let likelyBPM: Float = 128
    static let likelyOctaves: Float = 0.4
    /// A handover eases the phase and the beat length over this many of the grid's beats: a
    /// bar, so a phase off by half a beat moves at most 0.19 of a beat a beat faster or slower.
    static let handoverBeats: Float = 4
    /// Following, a grid whose beat differs by more than this share, or whose count moves by
    /// more than `handoverReach` beats past what the step explains, is a different grid.
    static let handoverTempoShare: Float = 0.01
    static let handoverReach: Float = 0.25

    /// A handover under way: the phase `offset` in beats, -0.5 to 0.5, and the beat length it
    /// left, each eased out from `startBeat` over `handoverBeats` of the grid's.
    struct Handover {
        var offset: Float
        var fromSeconds: Float
        var startBeat: Double

        /// The beat and beat length shown with the grid at `beat` with a beat of `grid`.
        func eased(at beat: Double, grid: Float) -> (beat: Double, seconds: Float) {
            let x = min(max(Float(beat - startBeat) / BeatClock.handoverBeats, 0), 1)
            let left = 1 - x * x * (3 - 2 * x)
            return (beat + Double(offset * left), grid + (fromSeconds - grid) * left)
        }
    }

    /// The beat's length in seconds.
    package private(set) var beatSeconds = defaultSeconds
    /// The share of the beat since the last one, 0 up to 1.
    package private(set) var phase: Float = 0
    /// The beats counted.
    package private(set) var beats = 0
    private(set) var isLocked = false
    /// How sure the lock is, 0 to 1: 0 unlocked, 1 for a lock on a grid, on intervals that agree
    /// or on the full vote, less for one on the sparse vote until its onsets have borne it out.
    private(set) var confidence: Float = 0
    private var seconds: Float = 0
    private var lastOnset: Float?
    private var lastLow: Float = 0
    private var wasTapped = false
    /// The last folded intervals, newest first, and how many of the 8 are filled.
    private var folded = SIMD8<Float>.zero
    private var foldedCount = 0
    /// The last 8 onsets while locked, newest in the lowest bit: 1 for one off the beat.
    private var fitHistory: UInt8 = 0
    /// The onsets' times, oldest first.
    private var history: [Float] = []
    /// The onsets of the longer time the sparse vote takes, oldest first, and its last two
    /// votes' beat lengths, newest first, 0 for one that didn't explain enough.
    private var sparse: [Float] = []
    private var sparseVoted = SIMD2<Float>.zero
    /// The last votes' beat lengths, newest first, 0 for one that didn't explain enough.
    private var voted = SIMD8<Float>.zero
    /// When the last vote was taken, what the votes then agreed on, and how many were taken.
    private var lastVote = -Float.infinity
    private var steady: Float?
    private(set) var votesTaken = 0
    /// Following a grid: the last grid beat and beat length it was given, and the handover
    /// under way, if any.
    private var followed: (beat: Double, seconds: Float)?
    private var handover: Handover?

    var bpm: Float { 60 / beatSeconds }

    /// Steps `dt` seconds with the low onset now, and says whether a beat began in them.
    package mutating func advance(lowOnset: Float, isTapped: Bool, dt: Float) -> Bool {
        // The first step tapped only notes the onset: a pulse still decaying from before isn't
        // a new one.
        let rose = isTapped && wasTapped && FlockEvents.isOnset(lowOnset, after: lastLow)
        lastLow = isTapped ? lowOnset : 0
        wasTapped = isTapped
        guard dt > 0 else { return false }
        // Off a grid it counts on from the phase and the beat length the grid left.
        (followed, handover) = (nil, nil)
        seconds += dt
        let silent = lastOnset.map({ seconds - $0 > Self.silentBeats * beatSeconds }) == true
        if isLocked && (!isTapped || silent) { unlock() }
        var began = false
        phase += dt / beatSeconds
        // Unlocked with onsets coming, the onsets are the beats; with none for a while, it
        // runs on its own again.
        let counting =
            isTapped && !isLocked && lastOnset.map { seconds - $0 < Self.countingSeconds } == true
        if counting {
            phase = min(phase, 0.999)
        } else if phase >= 1 {
            phase -= phase.rounded(.down)
            beats += 1
            began = true
        }
        if rose { began = hear() || began }
        return began
    }

    /// Follows a beat grid (ADR 0249): `beat` is the beat count at the played position, with
    /// its fraction the phase, `beatSeconds` the grid's beat, and `dt` the seconds since the
    /// last step. Locked from the first beat; says whether a beat began, as it does when the
    /// count moves on, or moves at all after a seek, `sought`. A count lower than the last
    /// without a seek is held, so a position that stepped back can't begin a beat twice. Before
    /// the first beat, `beat` under 0, it waits unlocked.
    ///
    /// Taking a grid after counting beats of its own, or a different grid, it hands over
    /// (ADR 0299): the count takes the grid's numbers at once, but the phase and the beat's
    /// length ease from where they were to the grid's over `handoverBeats`, so no beat comes
    /// early, late or twice (rule 4). A seek, or a clock that has begun no beat, takes the grid
    /// at once.
    package mutating func follow(
        beat: Double, beatSeconds grid: Float, sought: Bool = false, dt: Float = 0
    ) -> Bool {
        guard beat >= 0 else {
            isLocked = false
            confidence = 0
            followed = nil
            handover = nil
            return false
        }
        let shown = !sought && (beats > 0 || isLocked)
        let changed =
            followed.map { last in
                abs(grid - last.seconds) > Self.handoverTempoShare * last.seconds
                    || abs(beat - last.beat - Double(dt / grid)) > Double(Self.handoverReach)
            } ?? true
        defer { followed = (beat, grid) }
        if sought || !shown {
            handover = nil
        } else if changed {
            return handOver(to: beat, grid: grid, dt: dt)
        }
        let eased = handover?.eased(at: beat, grid: grid) ?? (beat: beat, seconds: grid)
        if handover.map({ beat - $0.startBeat >= Double(Self.handoverBeats) }) == true {
            handover = nil
        }
        let count = Int(eased.beat.rounded(.down))
        if isLocked, !sought, count < beats { return false }
        let began = !isLocked || count > beats || (sought && count != beats)
        beats = count
        phase = Float(eased.beat - Double(count))
        self.beatSeconds = eased.seconds
        isLocked = true
        confidence = 1
        return began
    }

    /// Starts a handover to the grid at `beat` from the phase and beat length now, `dt` on:
    /// the count is the grid's from here, the phase where it would be had nothing changed.
    /// Says whether a beat began, as it would have.
    private mutating func handOver(to beat: Double, grid: Float, dt: Float) -> Bool {
        let carried = phase + dt / beatSeconds
        let began = carried >= 1
        var offset = carried - Float(beat - beat.rounded(.down))
        offset -= offset.rounded()
        handover = Handover(offset: offset, fromSeconds: beatSeconds, startBeat: beat)
        let start = beat + Double(offset)
        beats = Int(start.rounded(.down))
        phase = Float(start - Double(beats))
        isLocked = true
        confidence = 1
        return began
    }

    /// Moves the count forward to the next multiple of `beats`, so the beat now, or the one
    /// about to begin, starts a phrase; says whether the beat now became its downbeat.
    mutating func align(to multiple: Int) -> Bool {
        let upcoming = phase > 0.5
        let target = upcoming ? beats + 1 : beats
        let aligned = (target + multiple - 1) / multiple * multiple
        beats = upcoming ? aligned - 1 : aligned
        return !upcoming
    }

    /// An onset at `seconds`: whether it began a beat.
    private mutating func hear() -> Bool {
        defer { lastOnset = seconds }
        keep(seconds)
        guard let lastOnset else { return countOnset() }
        let interval = seconds - lastOnset
        if isLocked {
            let whole = (interval / beatSeconds).rounded()
            guard whole <= Self.longestMatch else {
                pullPhase()
                return false
            }
            // On the grid by where it lands in the beat: on the beat, or on a half or a
            // quarter of one, which says nothing about where the beat is.
            let toBeat = phase > 0.5 ? 1 - phase : phase
            let onBeat = toBeat < Self.matchShare
            let toHalf = abs(phase - 0.5)
            let toQuarter = abs(phase * Self.partsPerBeat - (phase * Self.partsPerBeat).rounded())
            let onPart =
                toHalf < Self.matchShare || toQuarter / Self.partsPerBeat < Self.partShare
            fitHistory = fitHistory << 1 | (onBeat || onPart ? 0 : 1)
            weigh(onBeat: onBeat, onPart: onPart)
            if onBeat {
                if whole >= 1, abs(interval - whole * beatSeconds) < Self.matchShare * beatSeconds {
                    beatSeconds += (interval / whole - beatSeconds) * Self.tempoFollow
                    beatSeconds = min(max(beatSeconds, Self.shortestBeat), Self.longestBeat)
                }
                pullPhase()
                followVotes()
                return false
            }
            if onPart { return false }
            remember(interval)
            if let agreed = agreement(of: Self.agreeing) {
                return relock(at: agreed)
            }
            if let steady = steadyVote(),
                abs(steady - beatSeconds) >= Self.matchShare * beatSeconds
            {
                return relock(at: steady)
            }
            if confidence < Self.leastConfidence
                || fitHistory.nonzeroBitCount >= Self.misfitsToUnlock
                    && (history.count < Self.historyOnsets
                        || share(explainedBy: beatSeconds) < Self.unexplained)
            {
                unlock()
            }
            return false
        }
        remember(interval)
        if let agreed = agreement(of: Self.agreeing) {
            let began = phase > 0.5
            if began { beats += 1 }
            lock(at: agreed)
            return began
        }
        if let steady = steadyVote() { return lockOnTheGrid(at: steady, of: history) }
        if let steady = sparseVote() {
            return lockOnTheGrid(at: steady, of: sparse, confidence: Self.sparseConfidence)
        }
        return countOnset()
    }

    /// Keeps the onset at `time` for both votes and lets go of those older than each takes.
    private mutating func keep(_ time: Float) {
        Self.keep(time, in: &history, for: Self.historySeconds)
        Self.keep(time, in: &sparse, for: Self.sparseSeconds)
    }

    private static func keep(_ time: Float, in onsets: inout [Float], for seconds: Float) {
        if onsets.capacity < historyCount + 1 { onsets.reserveCapacity(historyCount + 1) }
        onsets.append(time)
        let stale = onsets.firstIndex { $0 >= time - seconds } ?? onsets.count
        onsets.removeFirst(max(stale, onsets.count - historyCount, 0))
    }

    /// Moves a sparse lock's confidence by an onset: up on the beat, down off the grid, and as
    /// it was on a part of a beat, which says little.
    private mutating func weigh(onBeat: Bool, onPart: Bool) {
        guard confidence < 1 else { return }
        if onBeat {
            confidence = min(confidence + Self.confidenceGained, 1)
        } else if !onPart {
            confidence -= Self.confidenceLost
        }
    }

    /// The share of the kept onsets' pairs a beat of `beat` seconds explains past chance: each
    /// interval up to `longestPair` counts by how near it lands to a whole number of beats, a
    /// half counting half, less what intervals at random would on average.
    private func share(explainedBy beat: Float) -> Float {
        share(explainedBy: beat, intervals: Self.pairIntervals(of: history))
    }

    private func share(explainedBy beat: Float, intervals: [Float]) -> Float {
        var sum: Float = 0
        let spread = 2 * Self.jitterSeconds * Self.jitterSeconds
        for interval in intervals {
            let halves = (2 * interval / beat).rounded()
            guard halves >= 1 else { continue }
            let miss = interval - halves * beat / 2
            let weight: Float = halves.truncatingRemainder(dividingBy: 2) == 0 ? 1 : 0.5
            sum += weight * exp(-miss * miss / spread)
        }
        let chance = 1.5 * Self.jitterSeconds * (2 * Float.pi).squareRoot() / beat
        return intervals.isEmpty ? 0 : sum / Float(intervals.count) - chance
    }

    /// The pairs of `onsets` no further apart than `longestPair`, each vote's beats are tried
    /// against: worked out once a vote, not once a beat tried.
    private static func pairIntervals(of onsets: [Float]) -> [Float] {
        var intervals: [Float] = []
        intervals.reserveCapacity(onsets.count * (onsets.count - 1) / 2)
        for later in onsets.indices {
            for earlier in onsets.indices where earlier < later {
                let interval = onsets[later] - onsets[earlier]
                if interval <= longestPair { intervals.append(interval) }
            }
        }
        return intervals
    }

    /// The beat length in range that explains the most of the kept onsets' pairs, leaning to
    /// `likelyBPM`, and the share it explains; nil with too few onsets.
    func votes() -> (seconds: Float, share: Float)? {
        guard history.count >= Self.historyOnsets else { return nil }
        return votes(of: Self.pairIntervals(of: history))
    }

    /// The beat length up to `longest` that explains the most of `intervals`, `leaning` to
    /// `likelyBPM` or not, and the share.
    private func votes(
        of intervals: [Float], upTo longest: Float = longestBeat, leaning: Bool = true
    ) -> (seconds: Float, share: Float) {
        func likely(_ beat: Float) -> Float {
            guard leaning else { return 1 }
            let octaves = log2(60 / beat / Self.likelyBPM) / Self.likelyOctaves
            return exp(-0.5 * octaves * octaves)
        }
        var best: (seconds: Float, share: Float, score: Float) = (0, 0, -1)
        var beat = Self.shortestBeat
        while beat <= longest {
            let share = share(explainedBy: beat, intervals: intervals)
            let score = share * likely(beat)
            if score > best.score { best = (beat, share, score) }
            beat *= 1 + Self.tryStep
        }
        // A finer look around the best.
        let found = best.seconds
        for step in -8...8 {
            let beat = found * (1 + Float(step) * Self.tryStep / 8)
            guard (Self.shortestBeat...longest).contains(beat) else { continue }
            let share = share(explainedBy: beat, intervals: intervals)
            let score = share * likely(beat)
            if score > best.score { best = (beat, share, score) }
        }
        return (best.seconds, best.share)
    }

    /// Votes on the kept onsets and says the beat length when the last `steadyVotes` votes
    /// each explained enough and agree.
    private mutating func steadyVote() -> Float? {
        guard seconds - lastVote >= Self.voteSeconds else { return steady }
        lastVote = seconds
        votesTaken += 1
        let vote = votes()
        for index in stride(from: 7, to: 0, by: -1) { voted[index] = voted[index - 1] }
        voted[0] = vote.map { $0.share >= Self.explained ? $0.seconds : 0 } ?? 0
        // An insertion sort of the newest votes, in place.
        var sorted = SIMD8<Float>(repeating: .infinity)
        for index in 0..<Self.steadyVotes { sorted[index] = voted[index] }
        for i in 1..<Self.steadyVotes {
            var j = i
            while j > 0 && sorted[j - 1] > sorted[j] {
                sorted.swapAt(j - 1, j)
                j -= 1
            }
        }
        let median = sorted[Self.steadyVotes / 2]
        steady = median
        for index in 0..<Self.steadyVotes
        where sorted[0] <= 0 || abs(sorted[index] - median) >= Self.agreeShare * median / 2 {
            steady = nil
        }
        return steady
    }

    /// Unlocked, with too few onsets for the full vote, votes on the longer time's and says the
    /// beat length when two votes in a row explain enough and agree.
    private mutating func sparseVote() -> Float? {
        guard history.count < Self.historyOnsets, sparse.count >= Self.sparseOnsets,
            seconds - sparse[0] >= Self.sparseSpan
        else {
            sparseVoted = .zero
            return nil
        }
        // With no lean: of a beat and its half, onsets this few say the slower, unless enough of
        // them fall between its beats.
        let vote = votes(
            of: Self.pairIntervals(of: sparse), upTo: Self.sparseLongestBeat, leaning: false)
        let beat = vote.seconds > Self.longestBeat ? vote.seconds / 2 : vote.seconds
        sparseVoted = SIMD2(vote.share >= Self.sparseExplained ? beat : 0, sparseVoted.x)
        guard sparseVoted.min() > 0,
            abs(sparseVoted.x - sparseVoted.y) < Self.agreeShare * sparseVoted.x / 2
        else { return nil }
        return sparseVoted.x
    }

    /// Locked, the beat length moves toward what the votes say when they say it steadily and
    /// near it, so jittered single intervals don't steer it.
    private mutating func followVotes() {
        guard let steady = steadyVote(), abs(steady - beatSeconds) < Self.agreeShare * beatSeconds
        else { return }
        beatSeconds += (steady - beatSeconds) * Self.tempoFollow
        confidence = 1
    }

    /// Locks at a beat of `seconds` from the votes on `onsets`, with the beat where most of them
    /// land on it: the onsets may be the bass between the kicks. Says whether a beat began.
    private mutating func lockOnTheGrid(
        at beat: Float, of onsets: [Float], confidence: Float = 1
    ) -> Bool {
        var best = (origin: seconds, count: -1)
        for origin in onsets {
            var count = 0
            for time in onsets {
                let place = (time - origin) / beat
                if abs(place - place.rounded()) < Self.matchShare { count += 1 }
            }
            if count > best.count { best = (origin, count) }
        }
        let place = (seconds - best.origin) / beat
        let into = place - place.rounded(.down)
        // This onset is on the beat, or just past it: a beat begins now.
        let began = into < Self.matchShare
        if began { beats += 1 }
        lock(at: beat, confidence: confidence)
        phase = began ? 0 : into
        return began
    }

    /// Unlocked, after onsets, an onset is a beat unless one began less than the shortest beat
    /// ago, measured from the last beat counted: onsets closer than that don't each restart
    /// the count. Running on its own, the first onset only sets the phase, since a beat
    /// began a moment ago and counting this one too would be two for one.
    private mutating func countOnset() -> Bool {
        let counting = lastOnset.map { seconds - $0 < Self.countingSeconds } == true
        guard counting else {
            phase = 0
            return false
        }
        guard phase * beatSeconds >= Self.shortestBeat * 0.9 else { return false }
        beats += 1
        phase = 0
        return true
    }

    /// Pulls the phase toward the onset, which is on a beat. An onset nearer the middle of the
    /// beat is off it, and moves nothing. The pull never takes the phase to 1, so the beat
    /// still begins in `advance`.
    private mutating func pullPhase() {
        let error = phase > 0.5 ? phase - 1 : phase
        guard abs(error) < 0.3 else { return }
        phase -= error * Self.phaseFollow
    }

    private mutating func lock(at seconds: Float, confidence: Float = 1) {
        beatSeconds = seconds
        isLocked = true
        self.confidence = confidence
        fitHistory = 0
        foldedCount = 0
        phase = 0
    }

    /// Locked, four intervals agree on a tempo off the grid. Near the tempo it has, the count
    /// and the phase stay; otherwise it starts again from this onset, counting the beat it was
    /// in the last half of. Says whether a beat began.
    private mutating func relock(at seconds: Float) -> Bool {
        guard abs(seconds - beatSeconds) >= Self.matchShare * beatSeconds else {
            beatSeconds = seconds
            fitHistory = 0
            foldedCount = 0
            return false
        }
        let began = phase > 0.5
        if began { beats += 1 }
        lock(at: seconds)
        return began
    }

    private mutating func unlock() {
        isLocked = false
        confidence = 0
        sparseVoted = .zero
        beatSeconds = Self.defaultSeconds
        foldedCount = 0
        fitHistory = 0
    }

    private mutating func remember(_ interval: Float) {
        // Zero, from a step too small to move the time, would never fold into range.
        guard interval > 0 else { return }
        var beat = interval
        while beat > Self.longestBeat { beat /= 2 }
        while beat < Self.shortestBeat { beat *= 2 }
        for index in stride(from: 7, to: 0, by: -1) { folded[index] = folded[index - 1] }
        folded[0] = beat
        foldedCount = min(foldedCount + 1, 8)
    }

    /// The median of the newest `count` folded intervals, if each is near it.
    private func agreement(of count: Int) -> Float? {
        guard foldedCount >= count else { return nil }
        var values = SIMD8<Float>(repeating: .infinity)
        for index in 0..<count { values[index] = folded[index] }
        // An insertion sort of at most four.
        for i in 1..<count {
            var j = i
            while j > 0 && values[j - 1] > values[j] {
                values.swapAt(j - 1, j)
                j -= 1
            }
        }
        let median =
            count % 2 == 1
            ? values[count / 2] : (values[count / 2 - 1] + values[count / 2]) / 2
        for index in 0..<count where abs(folded[index] - median) > Self.agreeShare * median {
            return nil
        }
        return median
    }
}

extension SIMD8 {
    fileprivate mutating func swapAt(_ i: Int, _ j: Int) {
        let kept = self[i]
        self[i] = self[j]
        self[j] = kept
    }
}
