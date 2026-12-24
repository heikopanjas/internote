import AppKit

@testable import Internote

/// Records the alerts and answers each with the button at `answer`, the default one unless a test changes it.
@MainActor
final class AlertSpy: AlertPresenting {
    var answer = 0
    private(set) var messages: [String] = []
    private(set) var details: [String] = []
    private(set) var buttons: [[String]] = []

    func show(_ message: String, detail: String, buttons: [String], in window: NSWindow) async -> Int {
        self.messages.append(message)
        self.details.append(detail)
        self.buttons.append(buttons)
        return self.answer
    }
}
