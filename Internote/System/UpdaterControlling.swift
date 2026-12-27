import Foundation

/// Sparkle's updater as the menu and the About tab use it. `SPUUpdater` is the live updater. `canCheckForUpdates` is key-value
/// observable, so the About tab's button binds its enabled state to it.
@MainActor
internal protocol UpdaterControlling: NSObjectProtocol {
    /// Whether a check can start now: not while one runs, and never before the updater started.
    var canCheckForUpdates: Bool { get }
    var automaticallyChecksForUpdates: Bool { get set }
    var automaticallyDownloadsUpdates: Bool { get set }
    func checkForUpdates() -> Void
}
