import Analysis
import Foundation

/// Where the app gets a song's map and the played position (ADR 0249): the visualizer reads no
/// file itself. `map` maps the file at a path, from the cache or by reading it once; `position`
/// is the seconds into the track playing, nil with nothing loaded.
public struct SongSource {
    public var map: @MainActor (String) async throws -> SongMap
    public var position: @MainActor () async -> Double?

    public init(
        map: @escaping @MainActor (String) async throws -> SongMap,
        position: @escaping @MainActor () async -> Double?
    ) {
        self.map = map
        self.position = position
    }
}

/// The played position between the app's reports of it: the last report run on at the
/// clock's pace while the reports move, held while they don't (a pause), and never run on
/// more than `longestRun` past the last report, so a stalled report can't carry it far.
struct PlayPosition {
    /// Reports this close together say the position isn't moving.
    static let stillSeconds = 0.02
    static let longestRun = 1.0

    private var last: (seconds: Double, at: Double)?
    private var moving = false

    /// The app reported `seconds` at `now`; nil, nothing loaded.
    mutating func report(_ seconds: Double?, at now: Double) {
        guard let seconds else {
            last = nil
            moving = false
            return
        }
        if let last {
            let ran = now - last.at
            // A seek moves it as far as playing would, or further: either way it moves.
            moving = abs(seconds - last.seconds) > Self.stillSeconds || ran < Self.stillSeconds
        }
        last = (seconds, now)
    }

    /// The position at `now`, nil before a report or with nothing loaded.
    func seconds(at now: Double) -> Double? {
        guard let last else { return nil }
        guard moving else { return last.seconds }
        return last.seconds + min(max(now - last.at, 0), Self.longestRun)
    }
}

/// Fetches the map of each track the visualizer hears of, in a task cancelled when the track
/// changes, and asks for the played position every `pollSeconds`. What comes back for a track
/// no longer playing is dropped.
@MainActor
final class SongFollower {
    static let pollSeconds = 0.25

    private let source: SongSource
    private let clock: () -> Double
    private var path: String?
    private var task: Task<Void, Never>?
    private var polling = false
    private var lastPoll = -Double.infinity
    private var position = PlayPosition()
    /// Counts the tracks followed, so a position asked for under the last one is dropped.
    private var generation = 0
    /// The map of the track playing, once it's ready.
    private(set) var map: SongMap?
    /// Hears the map of the track playing once it's ready, or why there is none.
    var mapped: (SongMap) -> Void = { _ in }
    var failed: (String) -> Void = { _ in }

    /// `clock` gives seconds on a steady clock, the one the frames are drawn by.
    init(source: SongSource, clock: @escaping () -> Double) {
        self.source = source
        self.clock = clock
    }

    /// The track playing now: a new path cancels the last map and starts this one's.
    func follow(path: String?) {
        guard path != self.path else { return }
        self.path = path
        generation += 1
        task?.cancel()
        task = nil
        map = nil
        position.report(nil, at: clock())
        guard let path else { return }
        let source = source
        task = Task { [weak self] in
            do {
                let map = try await source.map(path)
                guard let self, self.path == path else { return }
                self.map = map
                self.mapped(map)
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.path == path else { return }
                self.failed("no map of the track: \(error)")
            }
        }
    }

    /// The played position at `now`, asking the app again when it's due.
    func seconds(at now: Double) -> Double? {
        if !polling, now - lastPoll >= Self.pollSeconds {
            polling = true
            lastPoll = now
            let source = source
            let asked = generation
            Task { [weak self] in
                let seconds = await source.position()
                guard let self else { return }
                self.polling = false
                guard self.generation == asked else { return }
                self.position.report(seconds, at: self.clock())
            }
        }
        return position.seconds(at: now)
    }
}
