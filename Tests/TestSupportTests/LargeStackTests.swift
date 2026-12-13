import Foundation
import Testing

@testable import TestSupport

@Suite struct LargeStackTests {
    /// Mutation: dropping the executor preference from `LargeStackTrait.provideScope` runs the
    /// test on a pool thread, 512 KB.
    @available(macOS 15, *) @Test(.largeStack) func aTestWithTheTraitRunsOnALargeStack() {
        #expect(pthread_get_stacksize_np(pthread_self()) >= 64 << 20)
    }
}
