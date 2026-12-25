import AppKit

@testable import Internote

extension MentionPicker {
    /// Waits until the open list has its names. The list closes when its window stops being the key window, which the window of a
    /// test running at the same time can cause during the wait, so the list stops following that first.
    func waitForNames() async {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        await self.loadTask?.value
    }
}
