@testable import Internote

/// Counts quit requests instead of quitting the test host.
@MainActor
final class TerminatorSpy: ApplicationTerminating {
    private(set) var terminateCount = 0

    func terminate(_ sender: Any?) {
        self.terminateCount += 1
    }
}
