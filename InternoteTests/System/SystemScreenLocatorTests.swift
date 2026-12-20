import AppKit
import Testing

@testable import Internote

@MainActor
struct SystemScreenLocatorTests {
    let left = ScreenGeometry(frame: NSRect(x: 0, y: 0, width: 1000, height: 800), visibleFrame: NSRect(x: 0, y: 0, width: 1000, height: 775))
    let right = ScreenGeometry(
        frame: NSRect(x: 1000, y: 0, width: 1600, height: 1000), visibleFrame: NSRect(x: 1000, y: 80, width: 1600, height: 895))

    @Test func screenUnderThePointerWins() {
        let frame = SystemScreenLocator.visibleFrame(containing: NSPoint(x: 1200, y: 500), in: [self.left, self.right], fallback: nil)
        #expect(frame == self.right.visibleFrame)
    }

    @Test func fallbackAppliesWhenNoScreenContainsThePointer() {
        let fallback = NSRect(x: 1, y: 2, width: 3, height: 4)
        #expect(SystemScreenLocator.visibleFrame(containing: NSPoint(x: -50, y: -50), in: [self.left], fallback: fallback) == fallback)
    }

    @Test func liveLocatorReadsTheRealScreens() {
        // Reading screens and the pointer position has no side effects.
        _ = SystemScreenLocator().visibleFrameUnderPointer()
    }
}
