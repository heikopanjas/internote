import AppKit

/// A small picture of the main window on its paper, with a real note in it.
@MainActor
internal final class PaperPreviewView: NSView {
    private static let barHeight: CGFloat = 30
    private static let sidebarWidth: CGFloat = 104
    private static let tab = NSRect(x: 116, y: 5, width: 130, height: 20)

    internal let textView = MarkupTextView(frame: .zero)
    internal var paper = PaperSettings() {
        didSet {
            self.textView.tone = self.paper.page
            self.needsDisplay = true
        }
    }

    internal init(size: NSSize) {
        super.init(frame: NSRect(origin: .zero, size: size))
        self.textView.isEditable = false
        self.textView.isSelectable = false
        self.textView.margins = NSSize(width: 16, height: 14)
        let scrollView = NSScrollView(
            frame: NSRect(x: Self.sidebarWidth, y: Self.barHeight, width: size.width - Self.sidebarWidth - 1, height: size.height - Self.barHeight - 1))
        self.textView.frame = scrollView.bounds
        self.textView.autoresizingMask = [.width]
        scrollView.documentView = self.textView
        self.addSubview(scrollView)
        NSLayoutConstraint.activate([self.widthAnchor.constraint(equalToConstant: size.width), self.heightAnchor.constraint(equalToConstant: size.height)])
        self.setAccessibilityElement(true)
        self.setAccessibilityRole(.image)
        self.setAccessibilityLabel(String(localized: "Preview"))
    }

    internal required init?(coder: NSCoder) {
        return nil
    }

    override internal var isFlipped: Bool {
        return true
    }

    override internal func draw(_ dirtyRect: NSRect) {
        let sidebar = NSRect(x: 0, y: Self.barHeight, width: Self.sidebarWidth, height: self.bounds.height - Self.barHeight)
        let bar = NSRect(x: 0, y: 0, width: self.bounds.width, height: Self.barHeight)
        // The system's material can't be drawn; it looks about like this.
        (self.paper.sidebar.sidebar ?? PaperTone.color(0xEBEBEB)).setFill()
        sidebar.fill()
        self.paper.titleBar.titleBar.setFill()
        bar.fill()
        self.paper.titleBar.hairline.setFill()
        NSRect(x: 0, y: Self.barHeight - 1, width: self.bounds.width, height: 1).fill()
        for (index, color) in [NSColor.systemRed, .systemYellow, .systemGreen].enumerated() {
            color.setFill()
            NSBezierPath(ovalIn: NSRect(x: 12 + CGFloat(index) * 15, y: 10.5, width: 9, height: 9)).fill()
        }
        let tab = NSBezierPath(roundedRect: Self.tab, xRadius: Self.tab.height / 2, yRadius: Self.tab.height / 2)
        self.paper.page.page.setFill()
        tab.fill()
        self.paper.titleBar.tabEdge.setStroke()
        tab.stroke()
        // The titles of notes.
        NSColor.tertiaryLabelColor.setFill()
        for (index, width) in [58.0, 72, 44, 64, 52].enumerated() {
            NSBezierPath(roundedRect: NSRect(x: 16, y: sidebar.minY + 18 + CGFloat(index) * 20, width: width, height: 6), xRadius: 3, yRadius: 3).fill()
        }
        NSColor.separatorColor.setStroke()
        NSBezierPath(rect: self.bounds.insetBy(dx: 0.5, dy: 0.5)).stroke()
    }
}
