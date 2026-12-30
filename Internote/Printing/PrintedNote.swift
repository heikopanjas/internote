import AppKit

/// A note as it goes to paper: its title and what the settings show around it, and its text without anything only org or Internote needs.
internal struct PrintedNote: Equatable, Sendable {
    /// Marks the text of a web link; its value is the `URL`. A `.link` would be underlined.
    internal static let linkAttribute = NSAttributedString.Key("internote.printedLink")
    /// The size of printed text for the medium size on the screen, 15 points.
    private static let mediumSize = 11.0
    private static let screenSize = 15.0

    /// The `#+TITLE:`; a note without one starts with its text.
    internal let title: String?
    /// What the note is called everywhere else, for the later pages and the name of a file.
    internal let name: String
    /// Contexts, tags, and the other properties, as in the note header.
    internal let properties: String
    /// The org source below the header.
    internal let body: String
    internal let language: String?
    private let screenSettings: TypographySettings

    internal init(title: String?, name: String, properties: String, body: String, language: String?, settings: TypographySettings) {
        self.title = title
        self.name = name
        self.properties = properties
        self.body = body
        self.language = language
        self.screenSettings = settings
    }

    /// The look of notes in the size for paper. Ink is always black.
    internal var settings: TypographySettings {
        var settings = self.screenSettings
        settings.customTextSize = max(settings.pointSize * Self.mediumSize / Self.screenSize, TypographySettings.textSizes.lowerBound)
        settings.contrast = .strong
        return settings
    }

    /// The styled text. Hidden markup is taken out, or it would come along when text is copied from a PDF, targets of links included.
    @MainActor
    internal var text: NSAttributedString {
        let text = NSMutableAttributedString(attributedString: NoteStyler(settings: self.settings, language: self.language).styled(self.body))
        let whole = NSRange(location: 0, length: text.length)
        text.enumerateAttribute(.link, in: whole) { value, range, _ in
            if let link = (value as? String).flatMap(URL.init(string:)), ["http", "https", "mailto"].contains(link.scheme?.lowercased()) == true {
                text.addAttribute(Self.linkAttribute, value: link, range: range)
            }
        }
        text.removeAttribute(.link, range: whole)
        text.remove(Self.unprinted(in: text.string as NSString).union(text.hiddenMarkup))
        return text
    }

    /// The lines org doesn't export either: comments, keywords, the borders of blocks, and property drawers. A blank line goes along where
    /// two would be left. What is in a block is text, also when it looks like one of these.
    internal static func unprinted(in text: NSString) -> IndexSet {
        var removed = IndexSet()
        var blocks = OrgBlocks()
        // Only whole drawers in their places are hidden on the screen, so any other is text on paper too.
        let drawers = IndexSet(HeadingDrawers(in: text).drawers.flatMap { $0.hidden.location ..< $0.hidden.upperBound } + (Self.fileDrawer(in: text) ?? 0 ..< 0))
        var isAfterRemoved = false
        var isAfterBlank = true
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byLines) { _, content, range, _ in
            let line = text.substring(with: content).trimmingCharacters(in: .whitespaces)
            let isRemoved: Bool
            if drawers.contains(range.location) == true || blocks.advance(line) == true {
                isRemoved = true
            }
            else if blocks.isInside == true {
                isRemoved = false
            }
            else {
                isRemoved = line == "#" || line.hasPrefix("# ") == true || line.hasPrefix("#+") == true || (line.isEmpty == true && isAfterRemoved == true && isAfterBlank == true)
            }
            if isRemoved == true {
                removed.insert(integersIn: range.location ..< range.upperBound)
            }
            else {
                isAfterBlank = line.isEmpty
            }
            isAfterRemoved = isRemoved
        }
        return removed
    }

    /// A drawer of the file that isn't on its first line, so it isn't in the header.
    private static func fileDrawer(in text: NSString) -> Range<Int>? {
        let source = text as String
        return FileDrawer.range(in: source).map { range in
            let places = [range.lowerBound, range.upperBound].map { String(decoding: source.utf8.prefix($0), as: UTF8.self).utf16.count }
            return places[0] ..< places[1]
        }
    }
}
