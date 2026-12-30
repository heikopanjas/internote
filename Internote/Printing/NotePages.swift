import AppKit

/// The pages of a printed note on one size of paper: the title and the properties at the top of the first one, the title small on the
/// others, and the page number at the bottom. A title or properties that are longer than a page go on on the next one, like any text.
@MainActor
internal final class NotePages {
    /// The margins as fractions of the paper, about 24 millimeters on A4.
    private static let sideMargin: CGFloat = 0.115
    private static let endMargin: CGFloat = 0.085
    /// The title's size beside a first-level heading, as in the note header.
    private static let titleScale: CGFloat = 1.2
    private static let smallScale = 0.8
    /// The space below the title, as a part of the text size.
    private static let titleGap = 0.4

    internal let paper: NSSize
    private let note: PrintedNote
    /// The title, the properties, and the text. They keep the layout that the lines are drawn from.
    private let texts: [PrintedText]
    /// The lines of all of them, one below the other.
    private let lines: [PrintedText.Line]
    private let pages: [Range<Int>]
    /// The place of the text on every page.
    private let area: NSRect

    internal init(note: PrintedNote, paper: NSSize) {
        self.note = note
        self.paper = paper
        let area = NSRect(origin: .zero, size: paper).insetBy(dx: paper.width * Self.sideMargin, dy: paper.height * Self.endMargin)
        self.area = area
        let settings = note.settings
        let heading = NoteStyler(settings: settings).styled("* x").attribute(.font, at: 2, effectiveRange: nil) as? NSFont
        let titleFont = heading.flatMap { NSFont(descriptor: $0.fontDescriptor, size: $0.pointSize * Self.titleScale) }
        let title = NSAttributedString(string: note.title ?? "", attributes: [.font: titleFont as Any, .foregroundColor: NSColor.black])
        let properties = NSAttributedString(string: note.properties, attributes: Self.smallAttributes(settings))
        self.texts = [title, properties, note.text].map { PrintedText($0, width: area.width) }
        self.lines = Self.stacked(self.texts, gaps: [settings.pointSize * Self.titleGap, settings.lineHeight, 0])
        self.pages = PageBreaks.pages(self.lines.map(\.place), height: area.height)
    }

    /// The lines of several texts below each other, each followed by a gap. Blank lines at the start of a text are left out. The gap of an empty text
    /// counts too, but nothing comes before the first line.
    private static func stacked(_ texts: [PrintedText], gaps: [CGFloat]) -> [PrintedText.Line] {
        var stacked: [PrintedText.Line] = []
        var top: CGFloat = 0
        for (text, gap) in zip(texts, gaps) {
            let lines = text.lines.drop { $0.place.isBlank }
            let distance = top - (lines.first?.place.top ?? 0)
            let paragraphs = (stacked.last?.place.paragraph ?? -1) + 1
            stacked += lines.map { $0.moved(by: distance, paragraphs: paragraphs) }
            top = stacked.isEmpty == true ? 0 : (lines.isEmpty == true ? top : stacked[stacked.count - 1].place.bottom) + gap
        }
        return stacked
    }

    private static func smallAttributes(_ settings: TypographySettings) -> [NSAttributedString.Key: Any] {
        let font = NotesFontProvider.shared.font(family: settings.fontFamily, size: settings.pointSize * Self.smallScale)
        return [.font: font, .foregroundColor: NSColor.secondaryLabelColor]
    }

    internal var count: Int {
        return self.pages.count
    }

    // MARK: - Drawing

    /// Draws a page, counted from 0, into a flipped context whose origin is the paper's upper left corner.
    internal func draw(_ page: Int, in context: CGContext) -> Void {
        if page > 0 {
            self.drawSmall(self.note.name, at: self.area.minY / 2, isCentered: false)
        }
        self.drawSmall("\(page + 1) / \(self.count)", at: self.paper.height - self.area.minY / 2, isCentered: true)
        let lines = self.lines[self.pages[page]]
        for line in lines {
            let origin = CGPoint(x: self.area.minX + line.x, y: self.area.minY + line.place.top - lines[lines.startIndex].place.top)
            line.fragment.draw(at: origin, in: context)
            for link in line.links {
                let place = CGRect(x: origin.x + link.x.lowerBound, y: origin.y, width: link.x.upperBound - link.x.lowerBound, height: line.place.bottom - line.place.top)
                // Only a PDF takes them, in its own coordinates.
                context.setURL(link.url as CFURL, for: context.convertToDeviceSpace(place))
            }
        }
    }

    /// A line of small gray text around a height, cut where it is too long.
    private func drawSmall(_ text: String, at middle: CGFloat, isCentered: Bool) -> Void {
        var attributes = Self.smallAttributes(self.note.settings)
        let style = NSMutableParagraphStyle()
        style.alignment = isCentered == true ? .center : .natural
        style.lineBreakMode = .byTruncatingTail
        attributes[.paragraphStyle] = style
        let string = NSAttributedString(string: text, attributes: attributes)
        let height = string.size().height.rounded(.up)
        string.draw(with: NSRect(x: self.area.minX, y: middle - height / 2, width: self.area.width, height: height), options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine])
    }

    // MARK: - PDF

    /// The whole note as a PDF; empty when the system can't make one.
    internal func pdf() -> Data {
        let data = NSMutableData()
        var box = CGRect(origin: .zero, size: self.paper)
        let information = [kCGPDFContextTitle: self.note.name] as CFDictionary
        if let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &box, information) {
            NSGraphicsContext.saveGraphicsState()
            for page in 0 ..< self.count {
                context.beginPDFPage(nil)
                context.translateBy(x: 0, y: self.paper.height)
                context.scaleBy(x: 1, y: -1)
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
                self.draw(page, in: context)
                context.endPDFPage()
            }
            NSGraphicsContext.restoreGraphicsState()
            context.closePDF()
        }
        return data as Data
    }
}
