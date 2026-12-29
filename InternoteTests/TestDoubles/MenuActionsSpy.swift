import Foundation

@testable import Internote

/// Counts the app menu actions.
@MainActor
final class MenuActionsSpy: NSObject, AppMenuActions {
    private(set) var newNoteCount = 0
    private(set) var saveCount = 0
    private(set) var findCount = 0
    private(set) var queryCount = 0
    private(set) var aiQueryCount = 0
    private(set) var showMainWindowCount = 0
    private(set) var showSettingsCount = 0
    private(set) var showAboutCount = 0
    private(set) var closeTabCount = 0
    private(set) var checkForUpdatesCount = 0
    private(set) var showManualCount = 0
    private(set) var createPracticeNoteCount = 0

    func createPracticeNote(_ sender: Any?) {
        self.createPracticeNoteCount += 1
    }

    func showManual(_ sender: Any?) {
        self.showManualCount += 1
    }

    func newNote(_ sender: Any?) {
        self.newNoteCount += 1
    }

    func saveNotes(_ sender: Any?) {
        self.saveCount += 1
    }

    func find(_ sender: Any?) {
        self.findCount += 1
    }

    func queryNotes(_ sender: Any?) {
        self.queryCount += 1
    }

    func queryAI(_ sender: Any?) {
        self.aiQueryCount += 1
    }

    func showMainWindow(_ sender: Any?) {
        self.showMainWindowCount += 1
    }

    func showSettings(_ sender: Any?) {
        self.showSettingsCount += 1
    }

    func showAbout(_ sender: Any?) {
        self.showAboutCount += 1
    }

    func checkForUpdates(_ sender: Any?) {
        self.checkForUpdatesCount += 1
    }

    func closeTab(_ sender: Any?) {
        self.closeTabCount += 1
    }
}
