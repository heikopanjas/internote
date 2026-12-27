import AppKit

extension NSAccessibility {
    /// Has VoiceOver read a text that changed somewhere else than where the focus is.
    @MainActor
    internal static func announce(_ text: String) -> Void {
        Self.post(element: NSApplication.shared, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }
}
