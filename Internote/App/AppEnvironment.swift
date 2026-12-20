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

    internal static func live() -> AppEnvironment {
        let application = NSApplication.shared
        return AppEnvironment(
            preferences: Preferences(store: UserDefaults.standard), application: application, menuHost: application, terminator: application,
            folderChooser: .live, library: .live)
    }
}
