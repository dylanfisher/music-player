import Foundation

/// One snapshot the owner took from the tuning panel (ADR 0377), written as `snapshot.json`
/// beside the frame's PNG, for an agent to read with the owner's note: the track and where in
/// it, the build, every tuning value, and what the director, the camera and the music's
/// reading were at the frame drawn.
package struct VisualizerSnapshot: Codable, Equatable, Sendable {
    package struct Track: Codable, Equatable, Sendable {
        /// The file played, nil for a stream.
        package var path: String?
        package var artist: String?
        package var title: String
        /// How far into the track playback was, nil while the position isn't known.
        package var seconds: Double?

        package init(path: String?, artist: String?, title: String, seconds: Double?) {
            self.path = path
            self.artist = artist
            self.title = title
            self.seconds = seconds
        }
    }

    /// A tuning parameter: its name and values as Copy Settings writes them, and whether the
    /// owner moved it from its default.
    package struct Setting: Codable, Equatable, Sendable {
        package var name: String
        package var value: String
        package var defaultValue: String
        package var moved: Bool

        enum CodingKeys: String, CodingKey {
            case name, value, moved
            case defaultValue = "default"
        }
    }

    /// What the frames read at the frame drawn, each by its names in the source: the look the
    /// director holds and how it came in; the values it directed; the camera's pose and rig,
    /// and with the director on its shot, sequence and move; and the music's reading, the
    /// section and the track's reading. Nil where the director is off.
    package struct Frame: Codable, Equatable, Sendable {
        package var look: SnapshotFields?
        package var directed: SnapshotFields?
        package var camera: SnapshotFields
        package var reading: SnapshotFields?
        /// How the frame was drawn, which a render of the moment needs to draw it the same
        /// way (ADR 0406); nil in a snapshot whose writer didn't record it.
        package var drawn: Drawn?

        package init(
            look: SnapshotFields?, directed: SnapshotFields?, camera: SnapshotFields,
            reading: SnapshotFields?, drawn: Drawn? = nil
        ) {
            self.look = look
            self.directed = directed
            self.camera = camera
            self.reading = reading
            self.drawn = drawn
        }
    }

    /// How a frame was drawn (ADR 0406): the particles drawn, the drawable's size in pixels,
    /// the screen's headroom the frame was toned for, and how many times thinner the density
    /// field's sample was for the frames' time (`FeatureScale`).
    package struct Drawn: Codable, Equatable, Sendable {
        package var particles: Int
        package var width: Int
        package var height: Int
        package var headroom: Float
        package var splatThinning: Int

        package init(particles: Int, width: Int, height: Int, headroom: Float, splatThinning: Int) {
            self.particles = particles
            self.width = width
            self.height = height
            self.headroom = headroom
            self.splatThinning = splatThinning
        }
    }

    package var note: String
    package var taken: Date
    /// The commit the build was made from, as `scripts/bundle` records it; nil for a build it
    /// didn't make.
    package var commit: String?
    /// Nil when nothing was playing.
    package var track: Track?
    package var tuning: [Setting]
    package var frame: Frame

    package init(
        note: String, taken: Date, commit: String?, track: Track?, tuning: TuningValues,
        frame: Frame
    ) {
        self.note = note
        self.taken = taken
        self.commit = commit
        self.track = track
        self.tuning = Tune.allCases.map {
            Setting(
                name: $0.rawValue, value: tuning.text(of: $0),
                defaultValue: TuningValues.text($0.defaultValue, of: $0),
                moved: tuning.changes.contains($0))
        }
        self.frame = frame
    }

    /// The JSON written, keys sorted, the time to the second with the local offset.
    package func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Self.stamps().string(from: date))
        }
        return try encoder.encode(self)
    }

    package static func decoded(_ data: Data) throws -> VisualizerSnapshot {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let text = try container.decode(String.self)
            guard let date = Self.stamps().date(from: text) else {
                throw DecodingError.dataCorruptedError(
                    in: container, debugDescription: "\(text) isn't a time")
            }
            return date
        }
        return try decoder.decode(VisualizerSnapshot.self, from: data)
    }

    /// A time to the second, with the local offset, as the marks write theirs.
    private static func stamps() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = .current
        return formatter
    }
}
