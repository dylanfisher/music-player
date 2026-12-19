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
        /// What the app measured of the flock at the frame, and how its frames were paced
        /// (ADR 0410); nil in a snapshot whose writer didn't record them.
        package var measured: Measured?
        package var pacing: Pacing?
        /// What the frames and the Mac were doing around the frame (ADR 0410); nil in a
        /// snapshot whose writer didn't record it.
        package var conditions: Conditions?

        package init(
            look: SnapshotFields?, directed: SnapshotFields?, camera: SnapshotFields,
            reading: SnapshotFields?, drawn: Drawn? = nil, measured: Measured? = nil,
            pacing: Pacing? = nil, conditions: Conditions? = nil
        ) {
            self.look = look
            self.directed = directed
            self.camera = camera
            self.reading = reading
            self.drawn = drawn
            self.measured = measured
            self.pacing = pacing
            self.conditions = conditions
        }
    }

    /// What the app measured of the flock at a frame (ADR 0410), the values the director, the
    /// light and the camera's floor heard: the GPU's last occupancy count, each nil before the
    /// first (the share of the sphere's cells holding particles, the share of the frame's cells
    /// they fall in, the contrast, the flock's reach and the frame's fog); the light the
    /// occupancy gave the frame; a burst's scatter, 0 to 1; the camera's floor by its names; and
    /// the seconds the flock had stepped since it was made and since the track started.
    package struct Measured: Codable, Equatable, Sendable {
        package var occupancy: Float?
        package var lit: Float?
        package var contrast: Float?
        package var reach: Float?
        package var fog: Float?
        package var occupancyLight: Float
        package var scatter: Float
        package var floor: SnapshotFields
        package var flockSeconds: Float
        package var trackSeconds: Float

        package init(
            occupancy: Float?, lit: Float?, contrast: Float?, reach: Float?, fog: Float?,
            occupancyLight: Float, scatter: Float, floor: SnapshotFields, flockSeconds: Float,
            trackSeconds: Float
        ) {
            (self.occupancy, self.lit, self.contrast) = (occupancy, lit, contrast)
            (self.reach, self.fog, self.occupancyLight) = (reach, fog, occupancyLight)
            (self.scatter, self.floor) = (scatter, floor)
            (self.flockSeconds, self.trackSeconds) = (flockSeconds, trackSeconds)
        }

        /// Its values by name, the floor's under `floor.`, as a render's are compared with
        /// them (ADR 0410).
        package var fields: SnapshotFields {
            var fields = SnapshotValue.fields(
                of: (
                    occupancy: occupancy, lit: lit, contrast: contrast, reach: reach, fog: fog,
                    occupancyLight: occupancyLight, scatter: scatter, flockSeconds: flockSeconds,
                    trackSeconds: trackSeconds
                ), named: "")
            for (name, value) in floor { fields["floor." + name] = value }
            return fields
        }
    }

    /// How the frames before a snapshot's ran (ADR 0410): the step the frame took, after the
    /// clamp, and the screen's interval; and over the frames of the last
    /// `FrameStats.windowSeconds`, the intervals' average and worst, nil without one, how many
    /// there were, and how many took more than `FrameStats.droppedIntervals` intervals.
    package struct Pacing: Codable, Equatable, Sendable {
        package var step: Float
        package var nominal: Double
        var averageSeconds: Double?
        var worstSeconds: Double?
        package var frames: Int
        package var dropped: Int

        init(
            step: Float, nominal: Double, averageSeconds: Double?, worstSeconds: Double?,
            frames: Int, dropped: Int
        ) {
            (self.step, self.nominal) = (step, nominal)
            (self.averageSeconds, self.worstSeconds) = (averageSeconds, worstSeconds)
            (self.frames, self.dropped) = (frames, dropped)
        }
    }

    /// What the frames and the Mac were doing around a snapshot's frame (ADR 0410), for a
    /// stutter or a soft frame the owner saw. The frames': the screen's rate; the frame
    /// before's CPU time, from its start to its commit, this frame's wait for its drawable, the
    /// GPU's span of the last frame it reported and the part of it after the frame before had
    /// ended (its own; ADR 0423), each nil before there is one, and how many frames were on the
    /// GPU when the frame before was committed, itself among them; how often
    /// the density field's thinning changed in the last `RecentTimes.windowSeconds` and how
    /// long since it last did; the steer kernel the frame stepped with and how many are ready;
    /// whether the frame drew the HDR accents; how long since a map or its layers last arrived;
    /// and whether the particle count is the panel's, not the device's. The Mac's: its thermal
    /// state, Low Power Mode, the 1, 5 and 15 minute load averages, and whether the build is a
    /// debug one. And main's, nil until it sets them: whether playback was paused when the
    /// snapshot was asked for, how often the screen's parameters changed in the last
    /// `RecentTimes.windowSeconds`, and how long the window has been open.
    package struct Conditions: Codable, Equatable, Sendable {
        package var framesPerSecond: Int
        package var cpuMilliseconds: Double?
        package var drawableWaitMilliseconds: Double?
        package var gpuMilliseconds: Double?
        package var gpuOwnMilliseconds: Double?
        package var inFlight: Int?
        package var thinningChanges: Int
        package var thinningSeconds: Double?
        package var steerKernel: String
        package var readyKernels: Int
        package var accents: Bool
        package var mapSeconds: Double?
        package var particlesSet: Bool
        package var thermalState: String
        package var lowPower: Bool
        package var loadAverage: [Double]
        package var debugBuild: Bool
        package var paused: Bool?
        package var screenChanges: Int?
        package var windowSeconds: Double?

        package init(
            framesPerSecond: Int, cpuMilliseconds: Double?, drawableWaitMilliseconds: Double?,
            gpuMilliseconds: Double?, gpuOwnMilliseconds: Double?, inFlight: Int?,
            thinningChanges: Int, thinningSeconds: Double?, steerKernel: String,
            readyKernels: Int, accents: Bool, mapSeconds: Double?, particlesSet: Bool,
            thermalState: String, lowPower: Bool, loadAverage: [Double], debugBuild: Bool
        ) {
            (self.framesPerSecond, self.cpuMilliseconds) = (framesPerSecond, cpuMilliseconds)
            self.drawableWaitMilliseconds = drawableWaitMilliseconds
            (self.gpuMilliseconds, self.gpuOwnMilliseconds) = (gpuMilliseconds, gpuOwnMilliseconds)
            self.inFlight = inFlight
            (self.thinningChanges, self.thinningSeconds) = (thinningChanges, thinningSeconds)
            (self.steerKernel, self.readyKernels) = (steerKernel, readyKernels)
            (self.accents, self.mapSeconds, self.particlesSet) = (accents, mapSeconds, particlesSet)
            (self.thermalState, self.lowPower) = (thermalState, lowPower)
            (self.loadAverage, self.debugBuild) = (loadAverage, debugBuild)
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
        try Self.encoder().encode(self)
    }

    package static func decoded(_ data: Data) throws -> VisualizerSnapshot {
        try decoder().decode(VisualizerSnapshot.self, from: data)
    }

    /// What writes a snapshot, or a keep that holds one (ADR 0447).
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(Self.stamps().string(from: date))
        }
        return encoder
    }

    static func decoder() -> JSONDecoder {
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
        return decoder
    }

    /// A time to the second, with the local offset, as the marks write theirs.
    private static func stamps() -> ISO8601DateFormatter {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = .current
        return formatter
    }
}
