import AppKit

/// The Settings tabs. The window takes the height of the selected pane, so short panes leave no empty space.
@MainActor
internal final class SettingsTabViewController: NSTabViewController {
    override internal func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        if let controller = tabViewItem?.viewController {
            self.fitWindow(to: controller)
        }
    }

    /// Resizes the window to the pane's fitting size and keeps its top edge in place.
    internal func fitWindow(to controller: NSViewController) -> Void {
        guard let window = self.view.window else {
            return
        }
        let contentRect = NSRect(origin: .zero, size: controller.view.fittingSize)
        let size = window.frameRect(forContentRect: contentRect).size
        var frame = window.frame
        frame.origin.y += frame.height - size.height
        frame.size = size
        window.setFrame(frame, display: true, animate: window.isVisible)
    }
}
