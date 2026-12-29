import AppKit
import Sparkle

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
    internal let revealer: any FileRevealing
    internal let urlOpener: any URLOpening
    internal let alerts: any AlertPresenting
    internal let printer: any NotePrinting
    internal let pdfChooser: PDFChooser
    internal let updater: any UpdaterControlling
    /// Whether the updater runs. Debug builds never check, so a development build doesn't replace itself with a release.
    internal let updatesEnabled: Bool
    internal let info: AppInfo
    internal let manual: Manual
    internal let fontChooser: any FontChoosing
    internal let keychain: SecItemAPI
    /// For AI providers.
    internal let http: any HTTPClient
    /// For web pages a model asks for. It has nothing in common with the client above, neither keys nor cookies.
    internal let web: any WebLoading
    /// The current time, for new notes' names and `:CREATED:`.
    internal let now: () -> Date
    /// New notes' IDs: lowercase UUIDs.
    internal let makeID: () -> String

    #if DEBUG
    internal static let startsUpdater = false
    #else
    internal static let startsUpdater = true
    #endif

    internal static func live() -> AppEnvironment {
        let application = NSApplication.shared
        return AppEnvironment(
            preferences: Preferences(store: UserDefaults.standard), application: application, menuHost: application, terminator: application,
            folderChooser: .live, library: .live, shortcuts: .live, screens: SystemScreenLocator(), recycler: NSWorkspace.shared, revealer: NSWorkspace.shared,
            urlOpener: NSWorkspace.shared, alerts: AlertPresenter(), printer: NotePrinter(), pdfChooser: .live,
            // The updater keeps Sparkle's user interface alive, so the controller that made both isn't needed any longer.
            updater: SPUStandardUpdaterController(startingUpdater: Self.startsUpdater, updaterDelegate: nil, userDriverDelegate: nil).updater,
            updatesEnabled: Self.startsUpdater,
            info: AppInfo(bundle: .main),
            manual: .live,
            fontChooser: FontPanelChooser(),
            keychain: .live,
            // Nothing that is sent or received is written to disk.
            http: URLSession(configuration: .ephemeral),
            web: URLSession(configuration: .webPages),
            now: Date.init,
            makeID: { UUID().uuidString.lowercased() })
    }
}
