import AppKit

/// Shows a note's pages below each other for the print dialog, which asks for them anew when the paper changes.
@MainActor
internal final class NotePageView: NSView {
    /// The paper the dialog has chosen; a seam, since only a running print operation knows it.
    internal var paper: () -> NSSize? = {
        return NSPrintOperation.current?.printInfo.paperSize
    }
    internal private(set) var pages: NotePages
    private let note: PrintedNote

    internal init(note: PrintedNote, paper: NSSize) {
        self.note = note
        self.pages = NotePages(note: note, paper: paper)
        super.init(frame: .zero)
        self.fit()
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    private func fit() -> Void {
        self.setFrameSize(NSSize(width: self.pages.paper.width, height: self.pages.paper.height * CGFloat(self.pages.count)))
    }

    override internal var isFlipped: Bool {
        return true
    }

    override internal func knowsPageRange(_ range: NSRangePointer) -> Bool {
        if let paper = self.paper(), paper != self.pages.paper {
            self.pages = NotePages(note: self.note, paper: paper)
            self.fit()
        }
        range.pointee = NSRange(location: 1, length: self.pages.count)
        return true
    }

    override internal func rectForPage(_ page: Int) -> NSRect {
        return NSRect(origin: NSPoint(x: 0, y: self.pages.paper.height * CGFloat(page - 1)), size: self.pages.paper)
    }

    override internal func draw(_ dirtyRect: NSRect) {
        let height = self.pages.paper.height
        for page in 0 ..< self.pages.count where dirtyRect.intersects(self.rectForPage(page + 1)) == true {
            if let context = NSGraphicsContext.current?.cgContext {
                context.saveGState()
                context.translateBy(x: 0, y: height * CGFloat(page))
                self.pages.draw(page, in: context)
                context.restoreGState()
            }
        }
    }
}
