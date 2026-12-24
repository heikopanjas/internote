import AppKit

/// Shows an `NSAlert` as a sheet.
@MainActor
internal final class AlertPresenter: AlertPresenting {
    internal func show(_ message: String, detail: String, buttons: [String], in window: NSWindow) async -> Int {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.informativeText = detail
        for title in buttons {
            alert.addButton(withTitle: title)
        }
        // AppKit gives a button titled Cancel the Escape key instead of Return, also when it is the default one.
        alert.buttons.first?.keyEquivalent = "\r"
        return await alert.beginSheetModal(for: window).rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
    }
}
