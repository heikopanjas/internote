import AppKit

/// Prints a note with the system's dialog. `NotePrinter` is the live one.
@MainActor
internal protocol NotePrinting: AnyObject {
    /// The paper chosen last, for the PDF too.
    var paper: NSSize { get }

    func print(_ note: PrintedNote, in window: NSWindow) -> Void
}
