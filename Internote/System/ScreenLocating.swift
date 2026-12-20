import AppKit

/// Finds the visible frame of the screen under the mouse pointer.
@MainActor
internal protocol ScreenLocating {
    func visibleFrameUnderPointer() -> NSRect?
}
