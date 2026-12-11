import Analysis
import Playback

/// The live analysis of whatever the app plays through now. The output can change while the
/// window is open, so each read checks it is still the one analyzed and starts over on the new
/// one, which turns the old one's tap off. One thread at a time uses it: the render queue's,
/// or main's in the tests.
final class FlockAudio {
    private let current: () -> (any PlayedAudio)?
    private var audio: (any PlayedAudio)?
    private var analysis = LiveAnalysis(nil)

    /// `current` is the played audio of the output in use; nil, none to tap.
    init(current: @escaping () -> (any PlayedAudio)?) {
        self.current = current
    }

    var isTapping = false {
        didSet {
            follow()
            analysis.isTapping = isTapping
        }
    }

    func features(now: Double) -> LiveFeatures {
        follow()
        return analysis.features(now: now)
    }

    private func follow() {
        let now = current()
        guard now !== audio else { return }
        audio = now
        analysis = LiveAnalysis(now)
        analysis.isTapping = isTapping
    }
}
