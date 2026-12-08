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
struct BeatClock {
    static let defaultSeconds: Float = 0.5
    /// The tempos it folds an interval into, as beat lengths: 180 down to 70 BPM.
    static let shortestBeat: Float = 60.0 / 180
    static let longestBeat: Float = 60.0 / 70
    /// How near, in beats, an onset must land to the beat grid to count as on it.
    static let matchShare: Float = 0.12
    /// The same for an interval that is a part of a beat, as a share of the whole beat: under
    /// half the width of a quarter, so the grid's parts don't cover every interval.
    static let partShare: Float = 0.04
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
    /// Of the last 8 onsets, this many off the beat unlock it.
    static let misfitsToUnlock = 5
    /// How many folded intervals in a row must agree to lock.
    static let agreeing = 4
    /// Unlocked, it counts onsets as beats while the last came this recently.
    static let countingSeconds: Float = 2 * longestBeat

    /// The beat's length in seconds.
    private(set) var beatSeconds = defaultSeconds
    /// The share of the beat since the last one, 0 up to 1.
    private(set) var phase: Float = 0
    /// The beats counted.
    private(set) var beats = 0
    private(set) var isLocked = false
    private var seconds: Float = 0
    private var lastOnset: Float?
    private var lastLow: Float = 0
    private var wasTapped = false
    /// The last folded intervals, newest first, and how many of the 8 are filled.
    private var folded = SIMD8<Float>.zero
    private var foldedCount = 0
    /// The last 8 onsets while locked, newest in the lowest bit: 1 for one off the beat.
    private var fitHistory: UInt8 = 0

    var bpm: Float { 60 / beatSeconds }

    /// Steps `dt` seconds with the low onset now, and says whether a beat began in them.
    mutating func advance(lowOnset: Float, isTapped: Bool, dt: Float) -> Bool {
        // The first step tapped only notes the onset: a pulse still decaying from before isn't
        // a new one.
        let rose = isTapped && wasTapped && FlockEvents.isOnset(lowOnset, after: lastLow)
        lastLow = isTapped ? lowOnset : 0
        wasTapped = isTapped
        guard dt > 0 else { return false }
        seconds += dt
        if !isTapped && isLocked { unlock() }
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
        guard let lastOnset else { return countOnset() }
        let interval = seconds - lastOnset
        if isLocked {
            let whole = (interval / beatSeconds).rounded()
            guard whole <= Self.longestMatch else {
                pullPhase()
                return false
            }
            // On the beat when it lands near the grid, wherever that is in a long interval.
            let fits =
                whole >= 1 && abs(interval - whole * beatSeconds) < Self.matchShare * beatSeconds
            let parts = (interval * Self.partsPerBeat / beatSeconds).rounded()
            let fitsParts =
                parts >= 1
                && abs(interval - parts * beatSeconds / Self.partsPerBeat)
                    < Self.partShare * beatSeconds
            fitHistory = fitHistory << 1 | (fits || fitsParts ? 0 : 1)
            if fits {
                beatSeconds += (interval / whole - beatSeconds) * Self.tempoFollow
                beatSeconds = min(max(beatSeconds, Self.shortestBeat), Self.longestBeat)
                pullPhase()
                return false
            }
            // An onset on a part of a beat says nothing about where the beat is.
            if fitsParts { return false }
            remember(interval)
            if let agreed = agreement(of: Self.agreeing) {
                return relock(at: agreed)
            }
            if fitHistory.nonzeroBitCount >= Self.misfitsToUnlock { unlock() }
            return false
        }
        remember(interval)
        if let agreed = agreement(of: Self.agreeing) {
            let began = phase > 0.5
            if began { beats += 1 }
            lock(at: agreed)
            return began
        }
        return countOnset()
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

    private mutating func lock(at seconds: Float) {
        beatSeconds = seconds
        isLocked = true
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
