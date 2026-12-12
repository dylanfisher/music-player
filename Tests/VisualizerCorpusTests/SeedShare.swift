import Testing

/// A claim about what the director picks, held on a share of many seeds rather than on one.
/// A seed pinned so the director happens to make the pick a claim needs breaks whenever a
/// change redraws the picks, though the claim still holds on most seeds (docs/testing.md).
enum SeedShare {
    /// The seeds a share test runs by default.
    static let seeds = UInt32(1)...80

    /// Runs `answer` on each of `seeds` side by side, and records an issue unless it answers,
    /// not nil, on at least `bar` of them, naming the share and the seeds it failed on.
    /// Returns the answers, in the order of the seeds.
    static func expect<Answer: Sendable>(
        _ bar: Double, of seeds: ClosedRange<UInt32> = seeds, _ claim: String,
        sourceLocation: SourceLocation = #_sourceLocation,
        _ answer: @escaping @Sendable (UInt32) throws -> Answer?
    ) async throws -> [Answer] {
        let answers = try await withThrowingTaskGroup(of: (UInt32, Answer?).self) { group in
            for seed in seeds { group.addTask { (seed, try answer(seed)) } }
            return try await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        let held = seeds.compactMap { answers[$0] ?? nil }
        let failed = seeds.filter { (answers[$0] ?? nil) == nil }
        let share = Double(held.count) / Double(seeds.count)
        if share < bar {
            Issue.record(
                """
                \(claim): held on \(held.count) of \(seeds.count) seeds \
                (\(Int((share * 100).rounded()))%), under \(Int((bar * 100).rounded()))%; \
                failed on \(failed.map(String.init).joined(separator: ", "))
                """, sourceLocation: sourceLocation)
        }
        return held
    }
}
