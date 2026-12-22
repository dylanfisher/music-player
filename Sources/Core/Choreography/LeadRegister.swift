import Analysis

/// Where the melody stands in the track's own range of it (ADR 0507, plan entry 4h), from the
/// map's course of its register (`DeepMap.register`): the note now against the track's low and
/// high, as far as that range is wide (`CourseScale`), so the lead's climb to its top register
/// is the furthest the hue and the form's height go, and early phrases stay lower.
/// - The hue's lead takes `lowReach` of its pull at the track's lowest and all of it at its
///   highest, eased over `LeadVoice.easeSeconds`, while the melody, or the riff that plays its
///   notes, leads the hue.
/// - The place in the frame and the melody's path are the note's side of the track's range, not
///   of the last half minute's notes, while the melody leads the place.
/// - The camera's next eased move leans to the register of the `cameraBars` from now, eased over
///   `cameraEaseBars`: no camera move answers a note.
/// Under Lead voice, whose pulls it scales. With no course every value is the one it was, to
/// the bit. Values in, values out.
struct LeadRegister: Equatable, Sendable {
    /// The share of the hue's pull the melody takes at the track's lowest register.
    static let lowReach: Float = 0.5
    /// The bars the range eases in and out over, those the camera's lean averages the register
    /// over, and those it eases over.
    static let scaleBars: Float = 1
    static let cameraBars = 8.0
    static let cameraEaseBars: Float = 4

    private(set) var scale = CourseScale()
    /// The share of its pull the hue's lead takes now.
    private(set) var hueReach: Float = 1
    /// How high the register is over the next bars, -1 at the track's low to 1 at its high.
    private(set) var camera: Float = 0
    /// Where the last note heard stood in the range, 0 to 1.
    private var height: Float = 1
    /// How far the place is the note's in the track's range, by the melody's share of it.
    private(set) var placed: Float = 0

    /// Steps `dt` with the map's `course` of the register, nil with none, read `seconds` into
    /// the track, the melody on `key`, nil with none heard, `voice` who leads, bars of
    /// `barSeconds`.
    mutating func step(
        _ course: Course?, at seconds: Double, key: Float?, voice: LeadVoice, barSeconds: Float,
        dt: Float
    ) {
        scale.step(course?.range, ease: SongCues.share(dt, Self.scaleBars * barSeconds))
        placed = scale.share * voice.share(of: .melody, in: .place)
        if let key { height = scale.against(NoteCourses.register(ofKey: key)) }
        let melody = voice.share(of: .melody, in: .hue) + voice.share(of: .riff, in: .hue)
        let reach = 1 - scale.share * min(melody, 1) * (1 - Self.lowReach) * (1 - height)
        hueReach += (reach - hueReach) * SongCues.share(dt, LeadVoice.easeSeconds)
        let ahead = course?.presentMean(
            from: seconds, to: seconds + Self.cameraBars * Double(barSeconds))
        let lean = ahead.map { scale.share * (2 * scale.against($0) - 1) } ?? 0
        camera += (lean - camera) * SongCues.share(dt, Self.cameraEaseBars * barSeconds)
        if abs(camera) < 1e-4 && lean == 0 { camera = 0 }
    }

    /// `own`, the side of its lately played notes `key` is on, -1 to 1, taken to its side of the
    /// track's range.
    func side(_ own: Float, key: Float) -> Float {
        guard placed > 0 else { return own }
        return own + placed * (2 * scale.against(NoteCourses.register(ofKey: key)) - 1 - own)
    }
}
