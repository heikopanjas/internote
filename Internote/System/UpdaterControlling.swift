import Foundation

/// Sparkle's updater as the menu and the General settings use it. `SPUUpdater` is the live updater.
@MainActor
internal protocol UpdaterControlling: AnyObject {
    /// Whether a check can start now: not while one runs, and never before the updater started.
    var canCheckForUpdates: Bool { get }
    var automaticallyChecksForUpdates: Bool { get set }
    var automaticallyDownloadsUpdates: Bool { get set }
    func checkForUpdates() -> Void
}
