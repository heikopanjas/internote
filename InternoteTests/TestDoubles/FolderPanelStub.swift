import AppKit

@testable import Internote

/// Ends at once with a preset response and folder, and records the windows it was attached to.
@MainActor
final class FolderPanelStub: FolderPanel {
    var response: NSApplication.ModalResponse = .cancel
    var url: URL?
    private(set) var windows: [NSWindow] = []

    var chooser: FolderChooser {
        return FolderChooser { self }
    }

    /// Lets the next panel choose the folder.
    func choose(_ url: URL) {
        self.response = .OK
        self.url = url
    }

    func beginSheetModal(for window: NSWindow, completionHandler handler: @escaping (NSApplication.ModalResponse) -> Void) {
        self.windows.append(window)
        handler(self.response)
    }
}
