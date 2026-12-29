import AppKit

/// Shows the system's print dialog as a sheet.
@MainActor
internal final class NotePrinter: NotePrinting {
    /// Starts an operation with its dialog; a seam, since tests can't have one.
    internal var start: (NSPrintOperation, NSWindow) -> Void = { operation, window in
        operation.runModal(for: window, delegate: nil, didRun: nil, contextInfo: nil)
    }

    internal var paper: NSSize {
        return NSPrintInfo.shared.paperSize
    }

    internal func print(_ note: PrintedNote, in window: NSWindow) -> Void {
        self.start(Self.operation(for: note), window)
    }

    /// The pages have margins of their own, so the paper has none.
    internal static func operation(for note: PrintedNote) -> NSPrintOperation {
        let shared = NSPrintInfo.shared
        let info = NSPrintInfo()
        info.printer = shared.printer
        info.orientation = shared.orientation
        info.paperSize = shared.paperSize
        info.leftMargin = 0
        info.rightMargin = 0
        info.topMargin = 0
        info.bottomMargin = 0
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        let operation = NSPrintOperation(view: NotePageView(note: note, paper: info.paperSize), printInfo: info)
        operation.jobTitle = note.name
        operation.printPanel.options = [.showsCopies, .showsPageRange, .showsPaperSize, .showsOrientation, .showsPreview]
        return operation
    }
}
