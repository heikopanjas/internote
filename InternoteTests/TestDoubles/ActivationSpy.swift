@testable import Internote

/// Counts activations instead of bringing the test host to the front.
@MainActor
final class ActivationSpy: ApplicationActivating {
    private(set) var activationCount = 0

    func activate() {
        self.activationCount += 1
    }
}
