import Analysis
import Choreography
import Foundation

/// How much of a track's voice the voice figure holds (ADR 0481): the share of the seconds the
/// map's voice layer calls present in which the figure is on, stepped over the detector's
/// confidence a frame as the director steps it, ungated by the sound names; and, beside it, the
/// share of the other seconds in which it is on, which a drum must not raise. Before is the
/// detector as it is; after, the detector on the harmonic part with the thresholds lowered
/// inside the layer's stretches (`VoiceHold.onTheMix`).
enum HeldVoice {
    /// One run's frames, inside the layer's stretches and outside them, and those held.
    struct Share: Equatable {
        var present = 0
        var heldPresent = 0
        var absent = 0
        var heldAbsent = 0

        var inside: Double? { present == 0 ? nil : Double(heldPresent) / Double(present) }
        var outside: Double? { absent == 0 ? nil : Double(heldAbsent) / Double(absent) }

        static func + (a: Share, b: Share) -> Share {
            Share(
                present: a.present + b.present, heldPresent: a.heldPresent + b.heldPresent,
                absent: a.absent + b.absent, heldAbsent: a.heldAbsent + b.heldAbsent)
        }
    }

    /// The figure over `confidences`, one a frame at `framesPerSecond`, against `voice`, its
    /// thresholds lowered inside the layer's stretches if `lowers`.
    static func share(
        _ confidences: [Float], framesPerSecond: Double, voice: SoundLayers.Layer, lowers: Bool
    ) -> Share {
        var figure = VoiceFigure()
        var share = Share()
        let dt = Float(1 / framesPerSecond)
        var vocal = LiveFeatures.untapped.vocal
        for (frame, confidence) in confidences.enumerated() {
            let seconds = Double(frame) / framesPerSecond
            let present = voice.isPresent(at: seconds)
            vocal.confidence = confidence
            figure.step(
                vocal, heard: true, present: lowers && present, fade: 1, dt: dt)
            if present {
                share.present += 1
                if figure.isOn { share.heldPresent += 1 }
            } else {
                share.absent += 1
                if figure.isOn { share.heldAbsent += 1 }
            }
        }
        return share
    }

    /// The detector's confidence a frame at `framesPerSecond` over `file`, read only, on the
    /// harmonic part if `splitsVoice`.
    static func confidences(of file: URL, framesPerSecond: Double, splitsVoice: Bool) throws
        -> [Float]
    {
        let source = try TrackFeatures(url: file, splitsVoice: splitsVoice)
        var confidences: [Float] = []
        var frame = 0
        while true {
            frame += 1
            guard let live = try source.features(through: Double(frame) / framesPerSecond) else {
                return confidences
            }
            confidences.append(live.vocal.confidence)
        }
    }

    /// `voice-hold.md`: each track's held shares before and after, and all of them together.
    static func report(_ tracks: [(id: String, before: Share, after: Share)], commit: String)
        -> String
    {
        func share(_ value: Double?) -> String {
            value.map { String(format: "%.1f%%", 100 * $0) } ?? "–"
        }
        var text = "# How much of the voice layer's present seconds the voice figure holds\n\n"
        text += "Commit \(commit), \(tracks.count) tracks. Before: the detector as it is. After: "
        text += "the harmonic part, the thresholds lowered inside the layer (ADR 0481). Outside: "
        text += "the share of the other seconds held.\n\n"
        text += MusicReport.header(
            "track|present s|held before|held after|outside before|outside after")
        func row(_ id: String, _ before: Share, _ after: Share, fps: Double) -> String {
            MusicReport.line([
                id, String(format: "%.0f", Double(before.present) / fps), share(before.inside),
                share(after.inside), share(before.outside), share(after.outside),
            ])
        }
        let fps = CorpusRun.framesPerSecond
        for track in tracks { text += row(track.id, track.before, track.after, fps: fps) }
        text += row(
            "all", tracks.map(\.before).reduce(Share(), +), tracks.map(\.after).reduce(Share(), +),
            fps: fps)
        return text
    }
}
