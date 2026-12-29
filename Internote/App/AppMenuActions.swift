import Foundation

/// The menu actions that the app delegate handles.
@MainActor
@objc internal protocol AppMenuActions {
    func newNote(_ sender: Any?)
    func saveNotes(_ sender: Any?)
    func find(_ sender: Any?)
    func queryNotes(_ sender: Any?)
    func queryAI(_ sender: Any?)
    func showMainWindow(_ sender: Any?)
    func showSettings(_ sender: Any?)
    func showAbout(_ sender: Any?)
    func checkForUpdates(_ sender: Any?)
    func showManual(_ sender: Any?)
    func createPracticeNote(_ sender: Any?)
    /// ⌘W in windows without tabs: the main window handles Close Tab itself, earlier in the responder chain.
    func closeTab(_ sender: Any?)
}
