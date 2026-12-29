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
        var removed = Self.unprinted(in: text.string as NSString)
        text.enumerateAttribute(NoteStyler.hiddenMarkerAttribute, in: whole) { value, range, _ in
            if value != nil {
                removed.insert(integersIn: range.location ..< range.upperBound)
            }
        }
        for range in removed.rangeView.reversed() {
            text.deleteCharacters(in: NSRange(location: range.lowerBound, length: range.count))
        }
        return text
    }

    /// The lines org doesn't export either: comments, keywords, the borders of blocks, and property drawers. A blank line goes along where
    /// two would be left. What is in a block is text, also when it looks like one of these.
    private static func unprinted(in text: NSString) -> IndexSet {
        var removed = IndexSet()
        var isInBlock = false
        var isInDrawer = false
        var isAfterRemoved = false
        var isAfterBlank = true
        text.enumerateSubstrings(in: NSRange(location: 0, length: text.length), options: .byLines) { _, content, range, _ in
            let line = text.substring(with: content).trimmingCharacters(in: .whitespaces)
            let isRemoved: Bool
            if let isStart = OrgBlocks.isBorder(line), isInDrawer == false, isStart != isInBlock {
                isInBlock = isStart
                isRemoved = true
            }
            else if isInBlock == true {
                isRemoved = false
            }
            else if isInDrawer == true || line.uppercased() == ":PROPERTIES:" {
                isInDrawer = line.uppercased() != ":END:"
                isRemoved = true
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
}
