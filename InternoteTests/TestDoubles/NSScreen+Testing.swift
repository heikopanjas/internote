import AppKit

extension NSScreen {
    /// Where windows may be on the screen the tests run on. AppKit moves a window that is shown anywhere else, and a CI runner's
    /// screen is much smaller than a Mac's.
    static var testFrame: NSRect {
        return NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1024, height: 700)
    }
}
