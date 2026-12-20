import AppKit

/// Reads the real screens and pointer position.
@MainActor
internal struct SystemScreenLocator: ScreenLocating {
    internal func visibleFrameUnderPointer() -> NSRect? {
        var screens: [ScreenGeometry] = []
        for screen in NSScreen.screens {
            screens.append(ScreenGeometry(frame: screen.frame, visibleFrame: screen.visibleFrame))
        }
        return Self.visibleFrame(containing: NSEvent.mouseLocation, in: screens, fallback: NSScreen.main?.visibleFrame)
    }

    /// The visible frame of the screen that contains the point, or the fallback when no screen does.
    internal static func visibleFrame(containing point: NSPoint, in screens: [ScreenGeometry], fallback: NSRect?) -> NSRect? {
        for screen in screens where NSMouseInRect(point, screen.frame, false) {
            return screen.visibleFrame
        }
        return fallback
    }
}
