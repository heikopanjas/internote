import AppKit

@testable import Internote

/// Receives the installed menus instead of the test host.
@MainActor
final class MenuHostSpy: MainMenuHosting {
    var mainMenu: NSMenu?
    var windowsMenu: NSMenu?
    var helpMenu: NSMenu?
}
