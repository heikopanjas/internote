import AppKit

@testable import Internote

/// Ends at once with a preset file, or as canceled without one.
@MainActor
final class SavePanelStub: SavePanel {
    var url: URL?
    var nameFieldStringValue = ""
    private(set) var count = 0

    var chooser: PDFChooser {
        return PDFChooser { self }
    }

    func beginSheetModal(for window: NSWindow, completionHandler handler: @escaping (NSApplication.ModalResponse) -> Void) {
        self.count += 1
        handler(self.url == nil ? .cancel : .OK)
    }
}
