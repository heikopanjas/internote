import AppKit

@testable import Internote

/// Reports a fixed visible frame instead of the real screens.
@MainActor
struct ScreenLocatorStub: ScreenLocating {
    var visibleFrame: NSRect?

    func visibleFrameUnderPointer() -> NSRect? {
        return self.visibleFrame
    }
}
