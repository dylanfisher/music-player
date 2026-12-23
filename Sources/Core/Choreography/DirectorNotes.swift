import Analysis
import Foundation

/// Look-transition logging, state-change notes and melody palette handoffs for `Director`.
extension Director {
    /// Writes `text` to the log at the time and beat now.
    package mutating func note(_ text: String) {
        log.add(text, seconds: trackSeconds, beat: clock.beats)
    }

    /// Hears the melody, and brings its palette in or takes it out as `Melody` asks, unless
    /// the panel fixes the palette.
    mutating func followMelody(_ features: LiveFeatures, dt: Float, base: TuningValues) {
        let inUse = looks.look.palette == .melody
        // A palette the panel fixes takes no turn of the melody's, which it would refuse.
        let free = LookFrame.fixedLook(base).palette == .director
        let change = melody.step(
            features, dt: dt, inUse: inUse, perHour: free ? base.float(.melodyColor) : 0)
        guard let change, free else { return }
        if change == .enter {
            beforeMelody = looks.look.palette
            looks.usePalette(.melody, over: Self.melodyFade)
        } else {
            looks.usePalette(beforeMelody, over: Self.melodyFade)
        }
        note(
            String(
                format: "melody palette %@, confidence %.2f", change == .enter ? "in" : "out",
                melody.confidence))
    }

    /// The note heard so far says nothing after a change of track or a seek: the melody starts
    /// over, and its palette, if in play, goes. So do the key, the layers, the piano's note,
    /// the leads, and the riff and the drums' pattern.
    mutating func restartMelody() {
        melody = Melody()
        trackers = BeatTrackers()
        riffSteps.restart()
        colorist.restart()
        piano.restart()
        leadVoice.restart()
        leadChannels.restart()
        if looks.look.palette == .melody { looks.usePalette(beforeMelody, over: Self.melodyFade) }
    }

    /// Logs what changed since the last step: the tempo lock, a breakdown, the intensity
    /// crossing into or out of quiet and loud, and the calm.
    mutating func noteChanges() {
        if clock.isLocked != wasLocked {
            wasLocked = clock.isLocked
            note(
                wasLocked
                    ? String(
                        format: "tempo locked at %.1f BPM, confidence %.1f", clock.bpm,
                        clock.confidence) : "tempo unlocked"
            )
        }
        if cues.isBreakdown != wasBreakdown {
            wasBreakdown = cues.isBreakdown
            note(wasBreakdown ? "breakdown starts" : "breakdown ends")
        }
        let value = drive
        let now =
            switch zone {
            case -1: value > Self.quietIntensity + Self.zoneMargin ? 0 : -1
            case 1: value < Self.loudIntensity - Self.zoneMargin ? 0 : 1
            default: value < Self.quietIntensity ? -1 : value > Self.loudIntensity ? 1 : 0
            }
        if now != zone {
            if zone == -1 { note("out of quiet") }
            if zone == 1 { note("out of loud") }
            if now == -1 { note(String(format: "quiet, intensity %.2f", value)) }
            if now == 1 { note(String(format: "loud, intensity %.2f", value)) }
            zone = now
        }
        if character.traits.distance(to: loggedTraits) >= Self.characterLogged {
            loggedTraits = character.traits
            note("character from the sound: \(loggedTraits.description)")
        }
        let isCalm =
            character.calm > LookDirector.calmLooks - (wasCalm ? Self.calmLeaving : 0)
        if isCalm != wasCalm {
            wasCalm = isCalm
            note(String(format: isCalm ? "calm %.2f, slowing" : "calm over, %.2f", character.calm))
        }
    }
}
