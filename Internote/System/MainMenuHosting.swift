import AppKit

/// Holds the app's main menu and Window menu. `NSApplication` is the live host.
@MainActor
internal protocol MainMenuHosting: AnyObject {
    var mainMenu: NSMenu? { get set }
    var windowsMenu: NSMenu? { get set }
}
