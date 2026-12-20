import Foundation

/// Waits until `condition` holds, checking every 10 ms, for at most `timeout`. Returns whether it held.
@MainActor
@discardableResult
func waitUntil(timeout: Duration = .seconds(5), _ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while condition() == false {
        if ContinuousClock.now > deadline {
            return false
        }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return true
}
