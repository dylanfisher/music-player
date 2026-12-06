import Foundation
import Recommender

/// Keeps the Community Rating column's values in the index (ADR 0227): while the column
/// shows and the service's address and token are set, it asks music-recommender for every
/// release the library's tracks carry when the column starts showing, after a scan that
/// changed the library, and each `refreshSeconds` after it started showing. One fetch is out
/// at a time; every ask made while one is out is answered by one more fetch after it.
@MainActor
final class CommunityRatings {
    /// How often the values are fetched again while the column shows: the service's sync
    /// fetches a new release some time after the profile that names it.
    static let refreshSeconds = 3_600.0

    /// The calls to the service as set now; nil while its address or token isn't set.
    /// Setting it fetches if the column shows: at launch the table's layout can report the
    /// column before the app sets the service.
    var service: () -> CommunityService? = { nil } {
        didSet { refresh() }
    }
    /// Logs a failure and shows it in the status bar.
    var report: (String) -> Void = { _ in }
    /// Hears that a fetch's values are in the index, for the table to read again.
    var stored: () -> Void = {}
    private(set) var isShown = false

    private let releaseIDs: () async throws -> [Int]
    private let replace: ([CommunityValues]) async throws -> Void
    /// The newest fetch, and whether it is still waiting for the one before it to end, so an
    /// ask joins it instead of making another.
    private var tail: Task<Void, Never>?
    private var tailWaits = false
    private var timer: Task<Void, Never>?

    /// `releaseIDs` reads the library's release ids off the main thread; `replace` keeps a
    /// fetch's rows in place of the ones before.
    init(
        releaseIDs: @escaping () async throws -> [Int],
        replace: @escaping ([CommunityValues]) async throws -> Void
    ) {
        self.releaseIDs = releaseIDs
        self.replace = replace
    }

    /// Whether the column shows: fetches as it starts showing, and every `refreshSeconds`
    /// until it's hidden.
    func show(_ shown: Bool) {
        guard shown != isShown else { return }
        isShown = shown
        timer?.cancel()
        timer = nil
        guard shown else { return }
        refresh()
        timer = Task { [weak self] in
            while true {
                do {
                    try await Task.sleep(nanoseconds: UInt64(Self.refreshSeconds * 1e9))
                } catch {
                    return
                }
                self?.refresh()
            }
        }
    }

    /// Fetches every release's values, unless the column is hidden or the service isn't set.
    /// The task answers once the fetch that covers this ask has ended.
    @discardableResult
    func refresh() -> Task<Void, Never>? {
        guard isShown, service() != nil else { return nil }
        if let tail, tailWaits { return tail }
        let before = tail
        tailWaits = true
        let task = Task {
            _ = await before?.value
            // Asks from here on wait for this fetch instead of joining it.
            tailWaits = false
            await fetch()
        }
        tail = task
        return task
    }

    private func fetch() async {
        guard isShown, let service = service() else { return }
        let ids: [Int]
        do {
            ids = try await releaseIDs()
        } catch {
            return report("couldn't read the library's Discogs releases: \(error)")
        }
        let rows: [CommunityValues]
        do throws(RecommenderError) {
            rows = try await service.values(ids)
        } catch {
            return report("couldn't read the community ratings: \(error)")
        }
        do {
            try await replace(rows)
        } catch {
            return report("couldn't keep the community ratings: \(error)")
        }
        stored()
    }
}
