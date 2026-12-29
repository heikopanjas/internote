import AppKit

/// A panel that lets the user name a new file, shown as a sheet. `NSSavePanel` is the live panel.
@MainActor
internal protocol SavePanel: AnyObject {
    /// The chosen file once the panel ended with `.OK`.
    var url: URL? { get }
    var nameFieldStringValue: String { get set }

    func beginSheetModal(for window: NSWindow, completionHandler handler: @escaping (NSApplication.ModalResponse) -> Void)
}
