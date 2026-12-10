import Foundation
import Testing

extension Trait where Self == ConditionTrait {
    /// A test that runs the flock on the GPU over minutes or at millions of particles, or any
    /// GPU test over 2 s on a quiet machine that can't be made smaller without checking less:
    /// it costs a GPU every test in the target shares. `./scripts/test --changed` sets
    /// `TEST_SKIP_SOAK` to skip it, and the full gate's plain `./scripts/test` runs it (ADR 0270,
    /// ADR 0272).
    static var soak: Self {
        .enabled(
            if: ProcessInfo.processInfo.environment["TEST_SKIP_SOAK", default: ""].isEmpty,
            "a soak test, which ./scripts/test --changed skips")
    }
}
