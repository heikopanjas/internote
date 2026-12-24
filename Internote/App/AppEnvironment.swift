import AppKit

/// Every dependency of the app, as protocols. `live()` is the only place that names the real system objects.
@MainActor
internal struct AppEnvironment {
    internal let preferences: Preferences
    internal let application: any ApplicationActivating
    internal let menuHost: any MainMenuHosting
    internal let terminator: any ApplicationTerminating
    internal let folderChooser: FolderChooser
    internal let library: LibraryConfiguration
    internal let shortcuts: ShortcutRegistry
    internal let screens: any ScreenLocating
    internal let recycler: any Recycling
    internal let urlOpener: any URLOpening
    internal let alerts: any AlertPresenting
    /// The current time, for new notes' names and `:CREATED:`.
    internal let now: () -> Date
    /// New notes' IDs: lowercase UUIDs.
    internal let makeID: () -> String

    internal static func live() -> AppEnvironment {
        let application = NSApplication.shared
        return AppEnvironment(
            preferences: Preferences(store: UserDefaults.standard), application: application, menuHost: application, terminator: application,
            folderChooser: .live, library: .live, shortcuts: .live, screens: SystemScreenLocator(), recycler: NSWorkspace.shared, urlOpener: NSWorkspace.shared, alerts: AlertPresenter(),
            now: Date.init,
            makeID: { UUID().uuidString.lowercased() })
    }
}
