import AppKit

/// One tab of the Settings window.
@MainActor
internal protocol SettingsPane: AnyObject {
    var paneTitle: String { get }
    var paneSymbolName: String { get }

    /// Reads the current state again. The Settings window calls it whenever it opens.
    func refresh() -> Void
}
