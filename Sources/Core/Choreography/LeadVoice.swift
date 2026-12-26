import Analysis
import Foundation

/// Who leads each channel the eye follows (rule 12, 99u2): the hue, the shape's parameters and
/// axis, the orbs' arrangement and the place in the frame. Each driver reports a confidence,
/// 0 to 1. A channel's lead is the first driver in `Driver`'s order that may lead it and is at
/// or over its floor: chosen at a section's start, and between sections only once the lead
/// falls under its keep. The order decides, not the highest confidence, since the drivers'
/// confidences are not on one scale (a correlation, a ratio, a detector's share). With no
/// driver over its floor the channel is the director's own. Every driver has a share of each
/// channel, eased toward 1 for the lead and 0 for the rest. The hue reads its shares
/// (`HueLead`), the shape, the orbs and the place theirs (`LeadChannels`). Values in, values out, with no
/// randomness, so the same reports give the same leads.
package struct LeadVoice: Equatable, Sendable {
    package enum Channel: Int, CaseIterable, Sendable {
        case hue, shape, orbs, place

        static let count = allCases.count

        package var label: String {
            switch self {
            case .hue: "hue"
            case .shape: "shape"
            case .orbs: "orbs"
            case .place: "place"
            }
        }
    }

    /// The drivers, in the order they take a channel. A later driver (the riff, the voice) is
    /// a case here and a row in `row`, not a second table.
    package enum Driver: Int, CaseIterable, Sendable {
        /// The piano's struck notes, by `PianoKeys.confidence`, once one is struck.
        case piano
        /// The synth tracker's motif, by its confidence.
        case motif
        /// The acid line, by how far it is heard as one, as far as Acid Rise and its share of the
        /// answers let it (`AcidRise.leading`). Before the melody, which can follow the same
        /// notes: what moves in the line is its filter, so the hue is the filter's.
        case acid
        /// The analysis's melody, by `Melody.confidence`.
        case melody
        /// The riff, a figure of the melody's notes that repeats, by its figure's confidence
        /// (`RiffReading`), which is 0 until three of its cycles were heard. After the melody,
        /// whose notes it plays, so a riff takes a channel only where the melody isn't sure. It
        /// leads with the melody's key at its figure's last change (`RiffSteps`), which steps
        /// at a change and holds between.
        case riff
        /// The acid sweep, a resonance moving over the bass, by its confidence, which
        /// `SweepReading.trust` caps under its floor: wired, and on real music never leading.
        case sweep
        /// The key, by `KeyHue.confidence`.
        case key
        /// The element layers over a kick, as `Colorist` recolors by them. They have no hue
        /// of their own, so they never lead the hue: leading it would only hold it still.
        case layers
        /// The drums' accent pattern, by its confidence (`PatternReading`), which is 0 until
        /// three of its cycles were heard. After the layers, which lead the orbs over a kick.
        case accents
        /// The kick coming in as four on the floor while a riff led, for as long as it stays
        /// so, by the kick's confidence, which `DrumTracker.kickTrust` caps under its floor.
        case surge
        /// The sound's warmth, by how far it stands from neither warm nor cool.
        case timbre
        /// The bass, by how far it leads the parts (`BassLead`), once it plays notes to follow. Last,
        /// since it takes a channel only as the pick, over the rest. Never the hue.
        case bass
        /// The voice, by how far it leads the parts and a pitch of its own is heard (`PartLeads`).
        case voice

        package var label: String { row.label }
        /// Whether it may lead `channel`.
        func leads(_ channel: Channel) -> Bool {
            Self.channels[rawValue] & (1 << UInt8(channel.rawValue)) != 0
        }
        /// Whether it may lead `channel` as the pick alone, not by the table's order.
        func leadsPicked(_ channel: Channel) -> Bool {
            Self.pickedChannels[rawValue] & (1 << UInt8(channel.rawValue)) != 0
        }
        /// The confidence at which it may take a channel, and under which it loses one.
        var floor: Float { Self.floors[rawValue] }
        var keep: Float { Self.keeps[rawValue] }
        /// Whether it speaks in events, struck or sung notes, that a channel may follow one by
        /// one (`LeadChannels`), rather than a state that changes over seconds.
        var isFast: Bool { Self.fasts & 1 << UInt16(rawValue) != 0 }

        /// One driver's row of the table.
        struct Row: Sendable {
            var label: String
            var channels: Set<Channel>
            var floor: Float
            var keep: Float
            var fast = false
            /// The channels it leads as the pick alone.
            var picked: Set<Channel> = []
        }

        /// The table's channels, one bit a channel, and confidences, one lane a driver, worked
        /// out once in values that a step reads without allocating or retaining.
        static let count = allCases.count
        static let channels = table { bits($0.row.channels) }
        static let pickedChannels = table { bits($0.row.picked) }
        static let floors = table { $0.row.floor }
        static let keeps = table { $0.row.keep }
        static let fasts = allCases.reduce(UInt16(0)) {
            $1.row.fast ? $0 | 1 << UInt16($1.rawValue) : $0
        }

        private static func bits(_ channels: Set<Channel>) -> UInt8 {
            channels.reduce(UInt8(0)) { $0 | 1 << UInt8($1.rawValue) }
        }

        private static func table<Lane: SIMDScalar>(_ value: (Driver) -> Lane) -> SIMD16<Lane> {
            var lanes = SIMD16<Lane>()
            for driver in allCases { lanes[driver.rawValue] = value(driver) }
            return lanes
        }

        private var row: Row {
            switch self {
            case .piano:
                Row(
                    label: "piano", channels: [.hue, .shape, .place], floor: PianoKeys.sure,
                    keep: PianoKeys.unsure, fast: true)
            case .motif:
                Row(
                    label: "motif", channels: [.shape, .place], floor: Melody.clear,
                    keep: Melody.unclear, fast: true, picked: [.hue])
            case .acid:
                Row(
                    label: "acid line", channels: [.hue], floor: LeadVoice.floor,
                    keep: LeadVoice.keep)
            case .melody:
                Row(
                    label: "melody", channels: [.hue, .shape, .place], floor: Melody.clear,
                    keep: Melody.unclear, fast: true)
            case .riff:
                Row(
                    label: "riff", channels: [.hue, .shape, .orbs], floor: TrackerRun.leading,
                    keep: TrackerRun.leading, fast: true)
            case .sweep:
                Row(
                    label: "sweep", channels: [.shape, .orbs], floor: TrackerRun.leading,
                    keep: TrackerRun.leading)
            case .key:
                Row(label: "key", channels: [.hue], floor: LeadVoice.floor, keep: LeadVoice.keep)
            case .layers:
                Row(
                    label: "layers", channels: [.orbs], floor: LeadVoice.floor,
                    keep: LeadVoice.keep)
            case .accents:
                Row(
                    label: "accents", channels: [.orbs], floor: TrackerRun.leading,
                    keep: TrackerRun.leading, fast: true)
            case .surge:
                Row(
                    label: "surge", channels: [.orbs], floor: TrackerRun.leading,
                    keep: TrackerRun.leading)
            case .timbre:
                Row(
                    label: "timbre", channels: [.hue], floor: LeadVoice.floor,
                    keep: LeadVoice.keep)
            case .bass:
                Row(
                    label: "bass line", channels: [], floor: LeadVoice.floor,
                    keep: LeadVoice.keep, fast: true, picked: [.shape, .place])
            case .voice:
                Row(
                    label: "voice", channels: [], floor: LeadVoice.floor, keep: LeadVoice.keep,
                    fast: true, picked: [.hue, .shape, .place])
            }
        }
    }

    /// Each driver's confidence, one lane a driver by its raw value.
    package struct Reports: Equatable, Sendable {
        var confidences = SIMD16<Float>.zero

        package init() {}

        subscript(driver: Driver) -> Float {
            get { confidences[driver.rawValue] }
            set { confidences[driver.rawValue] = newValue }
        }
    }

    /// The floor and keep of a driver with none of its own.
    static let floor: Float = 0.5
    static let keep: Float = 0.3
    /// How long a handover's shares take to ease, to about two thirds.
    static let easeSeconds: Float = 2

    /// The confidences of the last step.
    package private(set) var reports = Reports()
    /// Each channel's lead, by its raw value, nil for the director's own.
    package private(set) var leads = [Driver?](repeating: nil, count: Channel.allCases.count)
    /// Each channel's shares, one lane a driver by its raw value.
    package private(set) var shares = [SIMD16<Float>](
        repeating: .zero, count: Channel.allCases.count)
    /// The channels a restart left the director's own, to say so at the next step.
    private var dropped: [Driver?] = []

    package init() {}

    package func lead(of channel: Channel) -> Driver? { leads[channel.rawValue] }

    package func share(of driver: Driver, in channel: Channel) -> Float {
        shares[channel.rawValue][driver.rawValue]
    }

    /// How far the drivers own `channel` together, 0 (the director's own) to 1: the sum of
    /// their shares, which a handover keeps at 1. The director's wanderers of a value the
    /// channel drives act only by the rest (rule 13).
    func owned(_ channel: Channel) -> Float {
        min(shares[channel.rawValue].sum(), 1)
    }

    /// A change of track or a seek: what was heard says nothing of what comes, so every channel
    /// is the director's own until a driver is over its floor again. The shares ease on.
    package mutating func restart() {
        if dropped.isEmpty { dropped = leads }
        leads = [Driver?](repeating: nil, count: Channel.allCases.count)
    }

    /// A frame of `dt` with `reports`; `sectionStart` lets every channel choose again, and
    /// `picks`, the score's for the section, go first in the order where they are over their
    /// floor (`Picks`). Returns the log's line when a lead changed, nil otherwise.
    package mutating func step(
        _ reports: Reports, sectionStart: Bool, picks: Picks = Picks(), dt: Float
    ) -> String? {
        self.reports = reports
        var changes: [String] = []
        for index in 0..<Channel.count {
            let channel = Channel(rawValue: index)!
            let lead = leads[index]
            let pick = picks[channel]
            func mayLead(_ driver: Driver) -> Bool {
                driver.leads(channel) || driver == pick && driver.leadsPicked(channel)
            }
            let holds = lead.map { reports[$0] >= $0.keep && mayLead($0) } ?? false
            // The score's pick takes its channel once it is over its floor, within its section
            // too: what the map hears there may only be heard live some seconds in.
            let takes = pick.map { $0 != lead && mayLead($0) && reports[$0] >= $0.floor }
            if sectionStart || !holds || takes == true {
                var chosen: Driver?
                // The pick first, then the table's order.
                for raw in -1..<Driver.count {
                    guard let driver = raw < 0 ? pick : Driver(rawValue: raw) else { continue }
                    if mayLead(driver)
                        && (holds && driver == lead || reports[driver] >= driver.floor)
                    {
                        chosen = driver
                        break
                    }
                }
                leads[index] = chosen
            }
            let before = dropped.isEmpty ? lead : dropped[index]
            if leads[index] != before {
                changes.append(
                    change(channel, from: before, sectionStart: sectionStart)
                        + (pick != nil && leads[index] == pick ? " (score)" : ""))
            }
            var target = SIMD16<Float>.zero
            if let chosen = leads[index] { target[chosen.rawValue] = 1 }
            shares[index] += (target - shares[index]) * SongCues.share(dt, Self.easeSeconds)
        }
        let restarted = !dropped.isEmpty
        dropped = []
        guard !changes.isEmpty else { return nil }
        return "lead " + changes.joined(separator: ", ")
            + (sectionStart ? ", section start" : restarted ? ", restart" : "")
    }

    /// "hue: key → melody 0.82", with why mid-section.
    private func change(_ channel: Channel, from: Driver?, sectionStart: Bool) -> String {
        let why =
            sectionStart || !dropped.isEmpty
            ? ""
            : from.map {
                reports[$0] < $0.keep ? String(format: " (%@ under %.2f)", $0.label, $0.keep) : ""
            } ?? ""
        return "\(channel.label): \(from?.label ?? Self.ownLabel) → \(describe(channel))\(why)"
    }

    /// The log's word for a channel with no lead, the director's own.
    static let ownLabel = "none"

    /// "melody 0.82", the lead and its confidence, or "none" for the director's own.
    package func describe(_ channel: Channel) -> String {
        guard let lead = lead(of: channel) else { return Self.ownLabel }
        return String(format: "%@ %.2f", lead.label, reports[lead])
    }

    /// The tuning panel's line.
    package var line: String {
        "lead  " + Channel.allCases.map { "\($0.label): \(describe($0))" }.joined(separator: " · ")
    }
}
