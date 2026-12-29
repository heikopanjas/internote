import AppKit
import UniformTypeIdentifiers

/// Asks the user in a sheet where a PDF goes. The panel itself asks before a file is replaced.
@MainActor
internal struct PDFChooser {
    internal static let live = PDFChooser {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        return panel
    }

    internal let makePanel: @MainActor () -> any SavePanel

    /// Returns the chosen file, or nil when the user cancels. The name can't have the two characters macOS keeps for paths.
    internal func chooseFile(named name: String, for window: NSWindow) async -> URL? {
        let panel = self.makePanel()
        panel.nameFieldStringValue = name.replacing(/[\/:]/, with: "-") + ".pdf"
        return await withCheckedContinuation { continuation in
            panel.beginSheetModal(for: window) { response in
                continuation.resume(returning: response == .OK ? panel.url : nil)
            }
        }
    }
}
