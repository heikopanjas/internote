import Foundation

@testable import Internote

/// Stands in for Sparkle's updater and counts the checks it starts.
@MainActor
final class UpdaterSpy: NSObject, UpdaterControlling {
    @objc dynamic var canCheckForUpdates = true
    var automaticallyChecksForUpdates = false
    var automaticallyDownloadsUpdates = false
    private(set) var checkCount = 0

    func checkForUpdates() {
        self.checkCount += 1
    }
}
