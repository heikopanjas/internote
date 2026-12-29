import AppKit

/// Opens and closes the popups of one window from the buttons in its title bar. Only one shows at a time.
@MainActor
internal final class PopupSwitcher {
    /// The event the app is handling; a seam, since tests have none.
    internal var currentEvent: () -> NSEvent? = {
        return NSApp.currentEvent
    }
    private let popups: [any WindowPopup]
    /// The popup that a click closed by making the window the key window, and when that was.
    private var closedByClick: (popup: any WindowPopup, time: TimeInterval?)?

    internal init(popups: [any WindowPopup]) {
        self.popups = popups
    }

    internal var shown: (any WindowPopup)? {
        return self.popups.first { $0.isShown == true }
    }

    internal func close() -> Void {
        self.shown?.close()
    }

    /// Opens the popup with `open`, or closes it when it shows, and any other one before.
    internal func toggle(_ popup: any WindowPopup, open: () -> Void) -> Void {
        let isShown = popup.isShown
        self.close()
        if isShown == false {
            open()
        }
    }

    /// A click on a title bar button. One on the button of the popup that shows closes the popup before the button gets the click, which
    /// would open it again.
    internal func clicked(_ popup: any WindowPopup, toggle: () -> Void) -> Void {
        let click = self.currentEvent()?.timestamp
        if click == nil || click != self.closedByClick?.time || popup !== self.closedByClick?.popup {
            toggle()
        }
    }

    /// A popup has the keyboard while it shows, so it is done when its window gets it.
    internal func windowDidBecomeKey() -> Void {
        if let popup = self.shown {
            self.closedByClick = (popup, self.currentEvent()?.timestamp)
            popup.close()
        }
    }
}
