import AppKit

/// The Settings window with one toolbar tab per pane. Every pane refreshes when the window opens.
@MainActor
internal final class SettingsWindowController {
    internal let window: NSWindow
    internal let panes: [NSViewController & SettingsPane]

    private let application: any ApplicationActivating

    internal init(panes: [NSViewController & SettingsPane], application: any ApplicationActivating) {
        self.panes = panes
        self.application = application
        let tabs = SettingsTabViewController()
        tabs.tabStyle = .toolbar
        for pane in panes {
            // The pane title becomes the window title while its tab is selected.
            pane.title = pane.paneTitle
            let item = NSTabViewItem(viewController: pane)
            item.label = pane.paneTitle
            item.image = NSImage(systemSymbolName: pane.paneSymbolName, accessibilityDescription: pane.paneTitle)
            tabs.addTabViewItem(item)
        }
        self.window = NSWindow(contentViewController: tabs)
        self.window.styleMask = [.titled, .closable]
        self.window.isReleasedWhenClosed = false
        if let firstPane = panes.first {
            tabs.fitWindow(to: firstPane)
        }
        self.window.center()
    }

    /// Opens the window, on the given pane's tab when there is one.
    internal func show(_ pane: (NSViewController & SettingsPane)? = nil) -> Void {
        if let pane = pane, let tabs = self.window.contentViewController as? NSTabViewController, let item = tabs.tabViewItem(for: pane) {
            tabs.tabView.selectTabViewItem(item)
        }
        for pane in self.panes {
            pane.refresh()
        }
        self.application.activate()
        self.window.makeKeyAndOrderFront(nil)
    }
}
