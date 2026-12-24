import AppKit
import Testing

@testable import Internote

@MainActor
struct AlertPresenterTests {
    @Test func theSheetReturnsTheChosenButton() async throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.orderOut(nil) }
        async let choice = AlertPresenter().show("Message", detail: "Detail", buttons: ["Cancel", "Go On"], in: window)
        #expect(await waitUntil { window.attachedSheet != nil })
        let sheet = try #require(window.attachedSheet)
        #expect(await waitUntil { sheet.defaultButtonCell?.title == "Cancel" })
        window.endSheet(sheet, returnCode: .alertSecondButtonReturn)
        #expect(await choice == 1)
    }
}
