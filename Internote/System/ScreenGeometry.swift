import AppKit

/// The full and visible frames of one screen.
internal struct ScreenGeometry: Equatable, Sendable {
    internal let frame: NSRect
    internal let visibleFrame: NSRect
}
