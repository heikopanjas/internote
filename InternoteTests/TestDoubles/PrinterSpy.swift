import AppKit

@testable import Internote

/// Records what would be printed.
@MainActor
final class PrinterSpy: NotePrinting {
    var paper = NSSize(width: 595, height: 842)
    private(set) var printed: [PrintedNote] = []

    func print(_ note: PrintedNote, in window: NSWindow) {
        self.printed.append(note)
    }
}
