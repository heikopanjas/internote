import AppKit

/// Asks the user for a folder in a sheet. New folders can be created right in the panel.
@MainActor
internal struct FolderChooser {
    internal static let live = FolderChooser {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = String(localized: "Choose")
        panel.message = String(localized: "Choose the folder for your notes. Internote reads and writes org files there.")
        return panel
    }

    internal let makePanel: @MainActor () -> any FolderPanel

    /// Calls `completion` with the chosen folder, or with nil when the user cancels.
    internal func chooseFolder(for window: NSWindow, completion: @escaping @MainActor (URL?) -> Void) -> Void {
        let panel = self.makePanel()
        panel.beginSheetModal(for: window) { response in
            completion((response == .OK) ? panel.url : nil)
        }
    }
}
