import AppKit

/// Asks the user something in a sheet. `AlertPresenter` is the live one.
@MainActor
internal protocol AlertPresenting: AnyObject {
    /// Shows the message with these buttons, the first of them the default one, and returns the index of the chosen button.
    func show(_ message: String, detail: String, buttons: [String], in window: NSWindow) async -> Int
}
