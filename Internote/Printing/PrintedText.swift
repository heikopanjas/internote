import AppKit

/// Lays out a text of a printed note in one long column and hands out its lines, which pages draw one by one. TextKit has no pages of its
/// own in TextKit 2.
@MainActor
internal final class PrintedText: NSObject, @preconcurrency NSTextContentStorageDelegate {
    /// How many pixels a point of a checkbox has: a system symbol only draws well into a bitmap.
    private static let checkboxScale: CGFloat = 8

    internal struct Line {
        internal let fragment: NSTextLineFragment
        internal let place: PageBreaks.Line
        internal let x: CGFloat
        /// The web links in it, with their place from the line's start.
        internal let links: [(url: URL, x: ClosedRange<CGFloat>)]

        /// The line in a text that starts further down, after this many other paragraphs.
        internal func moved(by distance: CGFloat, paragraphs: Int) -> Line {
            return Line(fragment: self.fragment, place: self.place.moved(by: distance, paragraphs: paragraphs), x: self.x, links: self.links)
        }
    }

    internal private(set) var lines: [Line] = []
    private let content = NSTextContentStorage()
    private let layout = NSTextLayoutManager()
    private let width: CGFloat
    private let text: NSAttributedString

    internal init(_ text: NSAttributedString, width: CGFloat) {
        self.width = width
        self.text = text
        super.init()
        let container = NSTextContainer(size: NSSize(width: width, height: 0))
        container.lineFragmentPadding = 0
        self.layout.textContainer = container
        self.content.addTextLayoutManager(self.layout)
        self.content.delegate = self
        self.content.textStorage?.setAttributedString(text)
        self.collectLines()
    }

    /// The drawn bullets, checkboxes, and tables, as in the editor.
    internal func textContentStorage(_ textContentStorage: NSTextContentStorage, textParagraphWith range: NSRange) -> NSTextParagraph? {
        if let table = DrawnTable.shown(in: self.text, range: range, width: self.width) {
            return NSTextParagraph(attributedString: table)
        }
        return ListMarker.shown(in: self.text, range: range).map { shown in
            shown.enumerateAttribute(.attachment, in: NSRange(location: 0, length: shown.length)) { value, _, _ in
                if let attachment = value as? NSTextAttachment, attachment.bounds.height > 0 {
                    attachment.image = attachment.image.flatMap(Self.bitmap)
                }
            }
            return NSTextParagraph(attributedString: shown)
        }
    }

    /// The image on white paper, in the resolution of a good printer.
    private static func bitmap(_ image: NSImage) -> NSImage? {
        let size = image.size
        return NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int((size.width * Self.checkboxScale).rounded(.up)), pixelsHigh: Int((size.height * Self.checkboxScale).rounded(.up)),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ).map { bitmap in
            bitmap.size = size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            NSColor.white.setFill()
            NSRect(origin: .zero, size: size).fill()
            image.draw(in: NSRect(origin: .zero, size: size))
            NSGraphicsContext.restoreGraphicsState()
            let printed = NSImage(size: size)
            printed.addRepresentation(bitmap)
            return printed
        }
    }

    private func collectLines() -> Void {
        var paragraph = 0
        self.layout.enumerateTextLayoutFragments(from: nil, options: [.ensuresLayout]) { fragment in
            let start = self.layout.offset(from: self.layout.documentRange.location, to: fragment.rangeInElement.location)
            let leadsOn = self.leadsOn(at: start)
            for line in fragment.textLineFragments {
                let bounds = line.typographicBounds.offsetBy(dx: fragment.layoutFragmentFrame.minX, dy: fragment.layoutFragmentFrame.minY)
                let isBlank = line.attributedString.attributedSubstring(from: line.characterRange).string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                let place = PageBreaks.Line(top: bounds.minY, bottom: bounds.maxY, paragraph: paragraph, isBlank: isBlank, leadsOn: leadsOn)
                self.lines.append(Line(fragment: line, place: place, x: bounds.minX, links: Self.links(in: line)))
            }
            paragraph += 1
            return true
        }
    }

    /// Whether the line at a place belongs to what follows: a heading, or the first row of a table and the line below it.
    private func leadsOn(at location: Int) -> Bool {
        let attributes = location < self.text.length ? self.text.attributes(at: location, effectiveRange: nil) : [:]
        if let table = attributes[NoteStyler.tableAttribute] as? DrawnTable, let row = attributes[NoteStyler.tableRowAttribute] as? Int {
            return row == table.edges.lowerBound
        }
        return attributes[NoteStyler.headingSpaceAttribute] != nil
    }

    private static func links(in line: NSTextLineFragment) -> [(url: URL, x: ClosedRange<CGFloat>)] {
        var links: [(url: URL, x: ClosedRange<CGFloat>)] = []
        line.attributedString.enumerateAttribute(PrintedNote.linkAttribute, in: line.characterRange) { value, range, _ in
            if let url = value as? URL {
                let start = line.locationForCharacter(at: range.location).x
                links.append((url, start ... max(line.locationForCharacter(at: range.upperBound).x, start)))
            }
        }
        return links
    }
}
