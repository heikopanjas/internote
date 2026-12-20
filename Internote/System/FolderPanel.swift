import AppKit

/// A panel that lets the user pick a folder, shown as a sheet. `NSOpenPanel` is the live panel.
@MainActor
internal protocol FolderPanel: AnyObject {
    /// The chosen folder once the panel ended with `.OK`.
    var url: URL? { get }

    func beginSheetModal(for window: NSWindow, completionHandler handler: @escaping (NSApplication.ModalResponse) -> Void)
}
