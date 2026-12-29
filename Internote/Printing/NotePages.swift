import AppKit

/// The pages of a printed note on one size of paper: the title and the properties at the top of the first one, the title small on the
/// others, and the page number at the bottom.
@MainActor
internal final class NotePages {
    /// The margins as fractions of the paper, about 24 millimeters on A4.
    private static let sideMargin: CGFloat = 0.115
    private static let endMargin: CGFloat = 0.085
    /// The title's size beside a first-level heading, as in the note header.
    private static let titleScale: CGFloat = 1.2
    private static let smallScale = 0.8

    internal let paper: NSSize
    private let note: PrintedNote
    private let text: PrintedText
    private let title: NSAttributedString
    private let properties: NSAttributedString
    private let pages: [Range<Int>]
    /// The place of the text on every page, and the height the title and the properties take of it on the first.
    private let area: NSRect
    private let titleHeight: CGFloat
    private let headerHeight: CGFloat

    internal init(note: PrintedNote, paper: NSSize) {
        self.note = note
        self.paper = paper
        let area = NSRect(origin: .zero, size: paper).insetBy(dx: paper.width * Self.sideMargin, dy: paper.height * Self.endMargin)
        self.area = area
        let settings = note.settings
        let heading = NoteStyler(settings: settings).styled("* x").attribute(.font, at: 2, effectiveRange: nil) as? NSFont
        let titleFont = heading.flatMap { NSFont(descriptor: $0.fontDescriptor, size: $0.pointSize * Self.titleScale) }
        self.title = NSAttributedString(string: note.title ?? "", attributes: [.font: titleFont as Any, .foregroundColor: NSColor.black])
        self.properties = NSAttributedString(string: note.properties, attributes: Self.smallAttributes(settings))
        let height = { (string: NSAttributedString) -> CGFloat in
            return string.length == 0 ? 0 : string.boundingRect(with: NSSize(width: area.width, height: .greatestFiniteMagnitude), options: Self.wrapping).height.rounded(.up)
        }
        let titleHeight = height(self.title)
        let gap = settings.pointSize * 0.4
        self.titleHeight = titleHeight == 0 ? 0 : titleHeight + gap
        let propertiesHeight = height(self.properties)
        let used = self.titleHeight + propertiesHeight
        self.headerHeight = used == 0 ? 0 : used + settings.lineHeight
        self.text = PrintedText(note.text, width: area.width)
        self.pages = PageBreaks.pages(self.text.lines.map(\.place), firstHeight: area.height - self.headerHeight, height: area.height)
    }

    private static let wrapping: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]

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
        var y = self.area.minY
        if page == 0 {
            self.title.draw(with: NSRect(x: self.area.minX, y: y, width: self.area.width, height: self.titleHeight), options: Self.wrapping)
            self.properties.draw(
                with: NSRect(x: self.area.minX, y: y + self.titleHeight, width: self.area.width, height: self.headerHeight - self.titleHeight), options: Self.wrapping)
            y += self.headerHeight
        }
        else {
            self.drawSmall(self.note.name, at: self.area.minY / 2, isCentered: false)
        }
        self.drawSmall("\(page + 1) / \(self.count)", at: self.paper.height - self.area.minY / 2, isCentered: true)
        let lines = self.text.lines[self.pages[page]]
        for line in lines {
            let origin = CGPoint(x: self.area.minX + line.x, y: y + line.place.top - lines[lines.startIndex].place.top)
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
