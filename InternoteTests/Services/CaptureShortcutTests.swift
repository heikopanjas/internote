import KeyboardShortcuts
import Testing

@testable import Internote

@MainActor
struct CaptureShortcutTests {
    @Test func captureShortcutStartsAsControlOptionN() {
        #expect(KeyboardShortcuts.Name.capture.rawValue == "capture")
        #expect(KeyboardShortcuts.Name.capture.initialShortcut == KeyboardShortcuts.Shortcut(.n, modifiers: [.control, .option]))
    }
}
